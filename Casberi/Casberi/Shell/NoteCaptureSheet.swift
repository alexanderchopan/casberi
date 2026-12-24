import SwiftUI
import SwiftData
import PhotosUI

/// THE NOTE CAPTURE SHEET (prd §969, 2026-09-28) — the one place in the app you WRITE.
///
/// §26 ruled that Casberi does not author: typed composer text never saves,
/// content is never editable, "if a real quick-jot itch emerges, it becomes a
/// deliberate capture path later — never an editor". This is that capture
/// path. It is the composer's own shape with the ask's parts gone — no model
/// chip, no ask chips, no answer — and it is not an editor: a note is
/// captured whole when the sheet closes and is never opened for editing
/// again (the sheet under a note draws its words; content is the record).
///
/// **Two verbs, one outcome.** Pulling the sheet down or pressing Done KEEPS
/// the note — it lands under `You` as a note thing, the same row a note
/// shared in from Apple Notes gets (§230a), so it stands in the Notes room.
/// Share hands the same words to the system share sheet, where Apple Notes'
/// extension (the only real door into Notes — it has no compose URL),
/// Messages, Mail and Obsidian take them; the note is kept regardless, so
/// nothing here is a silent blank jump. An empty sheet dismissed lands
/// nothing: saving is an outcome the toast reports, never a verb.
///
/// The typed-text-never-saves rule is UNTOUCHED for the ask surface: that
/// field asks, this one keeps, and the two are different sheets.
///
/// **Dictation is Apple's, and the band's mic is a VOICE NOTE (prd §971,
/// superseding §970's dictation).** The field is focused on appear, so the
/// keyboard's own mic key dictates into it on the phone, and the Mac's
/// system dictation types into the same field; nothing here draws a second
/// dictation door. The wide key follows the composer's foot rule — one
/// capsule, the one verb available: Record with nothing written, Stop while
/// recording, Done once there are words. Stop KEEPS a voice thing under
/// `You` — the audio and its transcript — and closes: one tap in, one tap
/// out, no review state, because a note is never edited after capture and
/// the audio is the record. A written sheet keeps words, an empty sheet
/// records; no sheet holds both. Holding the room's New tile lands here
/// recording (`ShellChrome.noteVoiceOnOpen`).
///
/// **Kept whole (prd §972).** Stop waits up to a second for the recognizer's
/// last words, the audio is stored once, and a call that takes the mic or a
/// sheet closed by another path keeps what was recorded. A voice note's
/// source is `You`, like every note here; there is no "Voice" room.
///
/// **A note can hold ONE picture (prd §974).** The band's photo disc opens
/// the system picker; the picked picture is drawn above the words, in the
/// lead's well, the way the sheet under the note draws it (`NoteEntryPhoto`).
/// It is stored on the note in `previewImageData` at the app's one stored
/// size — the 480pt / q0.7 JPEG every screenshot, folder image and journal
/// photograph already is — so the room's row, the lede's cover and the
/// sheet draw it with nothing new. Tapping the picture asks Change or
/// Remove, the profile photo's own dialog. A picture with no words keeps a
/// note titled "Photo"; a picture is words' company, never a recording's —
/// with one attached the wide key says Done, and while recording the disc
/// is greyed, because a voice note is its audio.
///
/// **A note of yours EDITS (prd §981, superseding §969's "never opened for
/// editing again").** The sheet's Edit disc (`Verb.Action.edit`) raises this
/// sheet over the note it came from: its words in the field, its picture in
/// the well. Closing it writes the change onto the SAME thing — its day, its
/// folder, its pin and its id stay — so the row keeps its place and nothing
/// lands twice. An edit emptied to nothing keeps the note as it was: deleting
/// is the long press's verb, confirmed, and a cleared field is not a delete.
/// The wide key never offers Record while editing, because a recording is a
/// new note and this sheet is changing an old one.
///
/// **A checklist, a scan and a link (prd §982).** The band's checklist key
/// turns the last line into an item (`○ `) or back, Return continues the
/// list and Return on an empty item ends it (`NoteChecklist`); the note keeps
/// items as `- [ ]`, which its sheet draws as circles you tick. The photo
/// disc became the attach disc: Choose a photo, Scan a document (Apple's
/// document camera — its first page is the picture, every page's words are
/// kept with the note), and Link something you keep, which writes
/// `[[its title]]` into the words.
///
/// **A note is ONE PAGE (prd §1099, superseding §983 item 4's page with three
/// keys).** A tap on a note of yours opens it here, not on a reading sheet
/// whose Edit then opened here: the note stands as its page — the title, the
/// words, a list's circles you tick — and a tap on the words brings the
/// keyboard. Since §1100 the words are ONE editor (`NoteEditor`, a
/// `UITextView`) that reads and writes: a circle is a key, the cursor lands
/// where you tap, and the list keys act at it; the long press's Edit lands
/// typing. The page SAVES AS YOU TYPE (`scheduleAutosave`), and a note
/// changed by hand says when in its date line. A VOICE NOTE opens here too: the player over its words,
/// which you can correct, and no title line, because its title is its first
/// words. Pin, Move, Lock, Share and Delete stay the long press's.
struct NoteCaptureSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Close the sheet; the words, if any, have already been kept.
    let onClose: () -> Void
    /// The kept note, for the shell's own landing (toast, flight).
    let onLand: (Thing) -> Void

    @State private var draft = ""
    /// The list's last box just ticked (prd §1193): "All done" for a beat.
    @State private var allDone = false
    /// Which line has the keyboard (prd §983): the title, or the words
    /// under it. Two fields over ONE `draft` — see `titleText`.
    @FocusState private var field: NoteField?
    private enum NoteField: Hashable { case title }
    /// The sheet's own mic (prd §971), never the composer's.
    @State private var voice = VoiceCapture()
    /// Stop was pressed and the recording is being kept (prd §972): the
    /// recognizer gets up to a second for its last words, and a second tap in
    /// that second must not keep the recording twice.
    @State private var stopping = false
    /// Bumped when Record meets a refused microphone (prd §973): the key
    /// shakes and the phone says so, the app's feel for a failure you caused.
    @State private var refusals = 0
    /// The note's one picture (prd §974): the bytes the note will store and
    /// the bitmap the well draws, decoded once at pick time.
    @State private var picture: NotePicture?
    @State private var pickerOpen = false
    @State private var pickerItem: PhotosPickerItem?
    /// Change or Remove, over a picture already attached.
    @State private var pictureDialogOpen = false
    @State private var deleteAsk = false
    /// The note being edited (prd §981), or nil for a new one. Read once, on
    /// appear, from `chrome.noteToEdit`.
    @State private var editing: Thing?
    /// The edited note's own picture has been read into the well. Until it
    /// has, a close keeps the stored picture rather than clearing it.
    @State private var editPictureRead = false
    /// The note opened to be READ first (prd §1099): from a row's tap, so no
    /// keyboard rises until a tap on the words asks for one. Read once, on
    /// appear, from `chrome.noteFocusOnOpen`.
    @State private var openedToRead = false
    /// The editor's handle (prd §1100): the capsule's tools act at its
    /// cursor, and its ticks are kept as they are made.
    @State private var editor = NoteEditorController()
    /// AUTOSAVE (prd §1100): the pending save, a beat after typing stops.
    @State private var autosave: Task<Void, Never>?
    /// The note this page made by autosaving a new one: on close it is
    /// reported as kept (the toast), or — emptied — taken back out.
    @State private var createdHere = false
    /// When the note was last changed by hand, as it opened (the date line).
    @State private var openedEditedAt: Date?
    /// The words as the page opened on them (prd §1099). A kept note is
    /// written back only when its words moved from these: opening and
    /// closing writes nothing, so a recording's full read or a sync landing
    /// while the page stood is never overwritten by the copy it opened with,
    /// and a note's own spelling (`* x`, `+ [X]`) is not normalised by a look.
    @State private var openedDraft: String?
    /// The document camera, and the words a scan read (prd §982) — kept with
    /// the note under what was typed, never poured into the field, where a
    /// page of receipt at the head rung would bury the sentence being written.
    @State private var scanOpen = false
    @State private var scanText: String?
    /// The sketch canvas (prd §1023): a drawing kept as the note's one picture.
    @State private var sketchOpen = false
    /// The link picker (prd §982).
    @State private var linkPickerOpen = false
    #if DEBUG
    /// The launch hooks have drafted their one note (see `onAppear`).
    private static var hooksSpent = false
    #endif

    /// Words to keep — with the checklist's bare circles taken out, so an
    /// item with nothing after it is not a note (prd §982).
    private var hasDraft: Bool {
        !NoteChecklist.stored(draft).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    /// Something to keep: words, or a picture alone (prd §974).
    private var hasContent: Bool { hasDraft || picture != nil }

    /// THE PAGE'S TWO LINES (prd §983), over one `draft`. Apple Notes sets
    /// the first line as the title and the rest as the note; a `TextField`
    /// sets one style, so the page is two fields — the title on one line,
    /// the words under it — and the draft is still one string, so keeping,
    /// sharing, the checklist and editing read it exactly as before.
    private var titleText: Binding<String> {
        Binding(get: { Self.split(draft).title },
                set: { new in draft = Self.join(new.replacingOccurrences(of: "\n", with: " "),
                                                Self.split(draft).body) })
    }
    private var bodyText: Binding<String> {
        Binding(get: { Self.split(draft).body },
                set: { new in draft = Self.join(Self.split(draft).title, new) })
    }
    static func split(_ draft: String) -> (title: String, body: String) {
        guard let cut = draft.firstIndex(of: "\n") else { return (draft, "") }
        return (String(draft[..<cut]), String(draft[draft.index(after: cut)...]))
    }
    static func join(_ title: String, _ body: String) -> String {
        body.isEmpty ? title : title + "\n" + body
    }

    /// The keyboard to the line being written: the title on a blank page,
    /// else the words.
    private func focusWords() {
        if draft.isEmpty && !isVoiceNote { field = .title } else { editor.focus() }
    }

    /// The page is a voice note's (prd §1099): the player over its words, and
    /// no title line — a voice note's title is its first words.
    private var isVoiceNote: Bool { editing.map { $0.isLive && $0.kind == .voice } ?? false }

    /// "28 September 2026 at 9:14 PM" — when the note was written, over the
    /// page, as Apple Notes dates it (prd §983). An edit keeps its own day;
    /// a note changed by hand since says when, as it opened (prd §1100):
    /// "September 28 · Edited 2 minutes ago".
    private var dateLine: String {
        let written = editing.flatMap { $0.isLive ? $0.capturedAt : nil }
        if let written, let edited = openedEditedAt, !createdHere {
            let day = written.formatted(.dateTime.month(.wide).day())
            let ago = edited.formatted(.relative(presentation: .named))
            return String(localized: "\(day) · Edited \(ago)")
        }
        return (written ?? openedAt).formatted(date: .long, time: .shortened)
    }
    @State private var openedAt = Date.now
    /// Starting counts (`VoiceCapture.isLive`): the key reads Stop from the
    /// first tap, so a second tap can never start a second recorder.
    private var isRecording: Bool { voice.isLive }

    /// The one explaining line (prd §748): what happens to the words, or,
    /// with the mic refused, the route to allowing it — the composer's own
    /// line, folded into the footnote so the screen keeps one sentence.
    private var footnote: Text {
        if voice.phase == .denied {
            return Text("No mic access. Allow Casberi in \(DS.settingsAppName)")
        }
        if isRecording { return Text("Kept in Notes when you stop") }
        if scanText != nil { return Text("Kept in Notes with the words on the page") }
        return Text("Kept in Notes when you close this")
    }

    /// The page draws its footnote only when it says what nothing else on the
    /// page does (prd §983, §748): the mic refused, a recording that keeps on
    /// Stop, a scan's words kept unseen. A blank page says nothing — it is a
    /// page.
    private var footnoteShown: Bool {
        voice.phase == .denied || isRecording || scanText != nil
    }

    var body: some View {
        VStack(spacing: 0) {
            // NOTHING AT THE TOP (design pass D54, 2026-12-10, §752): the
            // chevron disc, the centred date and "All notes" stood over the
            // title. The date is the page's, under the title; the way back is
            // the dock's leading seat (`seatBand`, §767), as on every pushed
            // page, with All notes beside it in the band.

            // THE PAGE (prd §983, superseding §969's heading-34 well): the
            // picture, the title on one line, the words under it — no box,
            // because the note is the page and not a card on it.
            page

            if footnoteShown {
                DSFootnote(footnote)
                    .padding(.horizontal, DS.Space.s4 + DS.Space.s1)
                    .padding(.bottom, DS.Space.s2)
            }

            // The live mic, the composer's own band (prd §970), which settles
            // in as recording starts (prd §973).
            if isRecording {
                VoiceListeningBand(voice: voice, word: String(localized: "Recording"))
            }

            // THE BAR (prd §983): the page's four tools on one capsule —
            // Checklist, Attach, Link, Share — and the wide key beside it
            // carrying the one verb available (Record, Stop, Done, §971). It
            // stands over the keyboard, where Apple Notes keeps its tools.
            // **ONLY WHILE YOU WRITE (owner, 2026-12-24).** At rest the bar
            // stood over the band as a second foot; a note being read keeps
            // the band alone. An empty page keeps it for Record, its one
            // verb, and a recording for Stop.
            if barStands { toolBar }

            // The dock's band under it (D54): the keyboard covers it (§865),
            // so the bar sits on the keyboard while typing.
            if !chrome.keyboardUp { seatBand }
        }
        // Black, never the slips' paper (tried 2026-12-23): on that grey Done
        // sank into the page and the page ran into the keyboard.
        .background(DS.page.ignoresSafeArea())
        // The band arriving and leaving moves the rows above it; that move
        // eases with the rest of the sheet's changes (prd §973).
        .animation(reduceMotion ? nil : DS.Motion.standard, value: isRecording)
        .animation(reduceMotion ? nil : DS.Motion.standard, value: picture != nil)
        // The system picker (prd §974), the profile photo's own door.
        .photosPicker(isPresented: $pickerOpen, selection: $pickerItem, matching: .images)
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task { @MainActor in
                if let raw = try? await item.loadTransferable(type: Data.self),
                   let attached = await NotePicture.prepared(raw) {
                    picture = attached
                    // A photo in place of a scanned page: the page's words
                    // leave with it.
                    scanText = nil
                }
                pickerItem = nil
            }
        }
        // A set picture can come off, not just be replaced — the profile
        // photo's dialog, word for word. A scan's words go with its page.
        .confirmationDialog("Your photo", isPresented: $pictureDialogOpen) {
            Button("Change photo") { DSHaptic.tap(); pickerOpen = true }
            if DocumentScan.isSupported {
                Button("Scan a document") { DSHaptic.tap(); scanOpen = true }
            }
            Button("Sketch over it") { DSHaptic.tap(); sketchOpen = true }
            Button("Remove photo", role: .destructive) {
                DSHaptic.tap(); picture = nil; scanText = nil
            }
            Button("Cancel", role: .cancel) {}
        }
        // Return inside a list continues it; Return on an empty item ends it.
        // The editor answers its own keys at the cursor (`NoteEditing`); this
        // is the `-noteType` hook's door, which appends to the draft.
        .onChange(of: draft) { old, new in
            // A dash on the title line stays a dash: bullets are the words'.
            let inWords = isVoiceNote || new.contains("\n")
            if let next = NoteChecklist.continued(old: old, new: new)
                ?? (inWords ? NoteChecklist.bulleted(old: old, new: new) : nil) { draft = next }
            scheduleAutosave()
        }
        .sheet(isPresented: $linkPickerOpen) {
            NoteLinkPicker { title in insertLink(title) }.padSheet()
        }
        // The canvas (prd §1023). Closing keeps: the drawing, flattened over
        // the page and whatever picture was under it, becomes the note's
        // picture through the one path a photo and a scan take.
        .sheet(isPresented: $sketchOpen) {
            NoteSketchSheet(over: picture?.image) { image in
                guard let image, let raw = image.jpegData(compressionQuality: 0.9) else { return }
                Task { @MainActor in
                    if let drawn = await NotePicture.prepared(raw) {
                        picture = drawn
                        scanText = nil
                        DSHaptic.success()
                    }
                }
            }
        }
        #if !targetEnvironment(macCatalyst)
        .fullScreenCover(isPresented: $scanOpen) {
            DocumentScannerView(onScan: { scan in
                scanOpen = false
                Task { @MainActor in
                    let read = await DocumentScan.read(scan)
                    if let page = read.picture { picture = page }
                    scanText = read.text
                    if read.picture != nil { DSHaptic.success() }
                }
            }, onCancel: { scanOpen = false })
            .ignoresSafeArea()
        }
        #endif
        .onAppear {
            // Held New (prd §970): recording when the sheet lands, keyboard
            // down. Consumed on read, so a later tap of New arrives typing,
            // as it should.
            var record = chrome.noteVoiceOnOpen
            chrome.noteVoiceOnOpen = false
            // The Edit disc (prd §981): open ON the note, consumed on read so
            // the next New arrives empty.
            // A tick is kept as it is made (§1099), whatever closes the page.
            editor.onTick = { if let editing { saveEdit(editing, quiet: true) } }
            editor.onFinish = {
                #if DEBUG
                NSLog("noteFinish: all done")
                #endif
                withAnimation(DS.Motion.bubble) { allDone = true }
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.6))
                    withAnimation(DS.Motion.standard) { allDone = false }
                }
            }
            let focusOnOpen = chrome.noteFocusOnOpen
            chrome.noteFocusOnOpen = true
            if let id = chrome.noteToEdit {
                chrome.noteToEdit = nil
                if let note = Self.note(id, in: modelContext) {
                    editing = note
                    openedToRead = !focusOnOpen
                    openedEditedAt = NoteEdits.edited(note)
                    // A kept list opens as circles (prd §982), under its
                    // title when the words alone would not make it.
                    draft = Self.editableDraft(note)
                    openedDraft = draft
                    // The picture through the one off-main decode, never a
                    // bitmap made here (`row-cost-audit.py`).
                    Task { @MainActor in
                        if picture == nil,
                           let pixels = await StoredPixels.prepared(for: note),
                           note.isLive, let bytes = note.previewImageData {
                            picture = NotePicture(bytes: bytes, image: pixels.image)
                        }
                        editPictureRead = true
                    }
                    record = false
                }
            }
            #if DEBUG
            // The hooks draft the FIRST new note of the launch. A launch
            // argument stays set for the whole process, so unguarded every
            // Edit opened on the hook's words and kept them over the note,
            // and every later New arrived pre-filled.
            if editing == nil, !Self.hooksSpent {
                Self.hooksSpent = true
                // `-noteVoice YES` — land recording, for the screen sweep. The
                // simulator has no microphone, so a pass shows the band and the
                // Stop key, never a transcript.
                if UserDefaults.standard.bool(forKey: "noteVoice") {
                    NSLog("[Casberi] noteVoice: raised")
                    record = true
                }
                // `-notePicture YES` — land with a picture attached (prd §974),
                // for the screen sweep: the simulator's photo library needs a
                // hand to pick from, so the hook draws one and attaches it the
                // way the picker would.
                // `-noteDraft "<text>"` — land with words already written (prd
                // §982), `○ ` items included, because a simulator booted by
                // `simctl` draws no keyboard to type them with.
                if let words = UserDefaults.standard.string(forKey: "noteDraft"), !words.isEmpty {
                    NSLog("[Casberi] noteDraft: %d characters", words.count)
                    draft = words.replacingOccurrences(of: "\\n", with: "\n")
                }
                if UserDefaults.standard.bool(forKey: "notePicture"),
                   let drawn = NotePicture.drawnSample() {
                    NSLog("[Casberi] notePicture: attached %d bytes", drawn.bytes.count)
                    picture = drawn
                }
            }
            #endif
            if record {
                startRecording()
            } else if openedToRead {
                // Opened from its row (prd §1099): the page, read; the
                // keyboard waits for a tap on the words.
            } else if editing != nil {
                // The long press's Edit lands typing. The thing sheet is
                // still leaving when this lands, and a field focused under a
                // presented sheet raises no keyboard.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(450))
                    focusWords()
                }
            } else {
                focusWords()
            }
        }
        #if DEBUG
        // `-noteType "…"` — type the note character by character, then keep
        // and close, for a screen recording of the whole capture (the
        // composer's `-composerType`, on the sheet that keeps).
        .task {
            guard let text = UserDefaults.standard.string(forKey: "noteType") else { return }
            try? await Task.sleep(for: .milliseconds(900))
            for ch in text {
                draft.append(ch)
                try? await Task.sleep(for: .milliseconds(ch == " " ? 90 : 60))
            }
            try? await Task.sleep(for: .milliseconds(1100))
            NSLog("[Casberi] noteType: kept %d characters", draft.count)
            DSHaptic.tap()
            keepAndClose()
        }
        #endif
        // A call or an alarm took the microphone (prd §972): capture stopped,
        // so keep what was recorded and close, rather than leave a clock
        // running over nothing.
        .onChange(of: voice.interrupted) { _, now in
            if now { stopAndKeep() }
        }
        // The Live Activity's Stop (`StopVoiceRecordingIntent`): keep and
        // close, as the page's own Stop does.
        .onReceive(NotificationCenter.default.publisher(for: .voiceRecordingStopRequested)) { _ in
            if isRecording { stopAndKeep() }
        }
        // The sheet went away by some path that is not its own (prd §972):
        // never leave the mic live behind it. What was recorded is kept, as a
        // pull-down keeps it.
        .onDisappear {
            if isRecording { stopAndKeep(closing: false) }
        }
        // The swipe down the composer also has: keep, then go. And the swipe
        // right every page has, unless a list line just took it to indent.
        .gesture(
            DragGesture(minimumDistance: 24)
                .onEnded { value in
                    let t = value.translation
                    let down = t.height > 80 && abs(t.width) < t.height
                    let back = t.width > 80 && abs(t.height) * 1.4 < t.width
                        && editor.lineSwipedAt.map { Date().timeIntervalSince($0) > 1.5 } ?? true
                    guard down || back else { return }
                    keepAndClose()
                }
        )
    }

    /// What the wide key says right now (prd §971, §973).
    private enum KeyVerb: Equatable { case record, stop, keeping, done }

    private var keyVerb: KeyVerb {
        if stopping { return .keeping }
        if isRecording { return .stop }
        return hasContent || editing != nil ? .done : .record
    }

    // MARK: - The picture (prd §974)

    /// The page (prd §983): the picture, the title, the words.
    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                // THE PICTURE (prd §974): above the words, in the lead's
                // well — the order the sheet under the note keeps.
                if let picture {
                    pictureWell(picture)
                        .padding(.bottom, DS.Space.s1)
                        .transition(.opacity)
                }
                if isVoiceNote, let editing, editing.isLive {
                    NoteVoicePlayer(thing: editing)
                        .padding(.horizontal, -DS.Space.s4)
                }
                if !isVoiceNote {
                    TextField(String(localized: "Title"), text: titleText)
                        .dsText(.heading34)
                        .foregroundStyle(DS.textPrimary)
                        .tint(DS.pickInk)
                        .focused($field, equals: .title)
                        .textFieldStyle(.plain)
                        .submitLabel(.next)
                        // Return on the title goes to the words, as in Notes.
                        .onSubmit { editor.focus() }
                }
                // The page's date (prd §983) — a fact, not a control, under
                // the title since D54 (it stood centred over the page). The
                // list's last tick turns it to "All done" for a beat, on the
                // page itself: a toast stands behind this sheet (prd §1193).
                ZStack(alignment: .leading) {
                    if allDone {
                        DSStamp(word: String(localized: "All done"), weight: .good, glyph: "checkmark")
                            .transition(.scale(scale: 0.6, anchor: .leading).combined(with: .opacity))
                    } else {
                        Text(dateLine)
                            .dsText(.label15)
                            .foregroundStyle(DS.textTertiary)
                            .lineLimit(1)
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // THE WORDS (prd §1100): one editor that reads and writes.
                NoteEditor(text: isVoiceNote ? $draft : bodyText,
                           placeholder: String(localized: "Note"),
                           controller: editor,
                           onLinkTrigger: { linkPickerOpen = true })
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, DSRoomChassis.leadInset)
            // A page's top inset (D54): the bar that stood here is gone, so
            // the title keeps the room it sat under.
            .padding(.top, DS.Space.s6)
            .padding(.bottom, DS.Space.s6)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    /// THE DOCK'S BAND, ON THE PAGE (design pass D54; §767): the leading seat
    /// as the back door, where every pushed page has it — drawn here because
    /// the page rises over the shell's dock (and, over a sheet, as a cover
    /// with no dock under it). The seat stands on the shell's own metrics
    /// (`clusterInset`, `SeatCentre`, `SeatInset`), so it lands on the seat's
    /// spot. ALL NOTES (prd §1207 item 6) is the band's other door: the page
    /// you write on is the door to the ones you wrote, and it keeps this one
    /// first, as the way back does.
    private var seatBand: some View {
        HStack(spacing: DS.Space.s3) {
            AvatarChip(onAccounts: {}, size: DSDock.agentSize(fold: chrome.fold),
                       onBack: { DSHaptic.tap(); keepAndClose() })
                .accessibilityLabel(hasContent ? Text("Keep the note and go back") : Text("Back to your things"))
                .modifier(DSDock.SeatCentre())
            Spacer(minLength: 0)
            Button {
                DSHaptic.tap()
                keepAndClose()
                chrome.sourceRequest = Pinboard.room
                // Read from the +: its thread goes with the page.
                chrome.homeAdding = nil
            } label: {
                Text("All notes")
                    .dsText(.body20)
                    .foregroundStyle(DS.textSecondary)
                    .frame(height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
            moreDisc
        }
        .padding(.leading, DSDock.clusterInset)
        .padding(.trailing, DSDock.clusterInset)
        .modifier(DSDock.SeatInset())
        .transition(.opacity)
    }

    private var barStands: Bool {
        chrome.keyboardUp || isRecording || stopping || keyVerb == .record
    }

    /// **MORE (owner, 2026-12-24: "if i open a note ther eisn't a way there
    /// inside to delete it").** The row's own menu, on the page: Move to
    /// folder, Lock, Share, Delete. Share left the bar for it.
    @ViewBuilder private var moreDisc: some View {
        if hasContent || editing != nil {
            let side = DSDock.agentSize(fold: chrome.fold)
            Menu {
                if let note = editing, note.isLive {
                    let current = note.folder
                    Menu {
                        ForEach(NoteFolderName.list(stored: NoteFolderStore.shared.names,
                                                    filed: [current]), id: \.self) { name in
                            Button { file(note, in: name) } label: {
                                if current.map(NoteFolderName.key) == NoteFolderName.key(name) {
                                    Label(name, systemImage: "checkmark")
                                } else {
                                    Text(verbatim: name)
                                }
                            }
                        }
                        if current != nil {
                            Button { file(note, in: nil) } label: {
                                Label("Remove from folder", systemImage: "folder.badge.minus")
                            }
                        }
                    } label: {
                        Label("Move to folder", systemImage: "folder")
                    }
                    if NoteLock.canLock(note) {
                        Button {
                            autosave?.cancel()
                            saveEdit(note, quiet: true)
                            chrome.lockNote(note, context: modelContext)
                            if NoteLock.isLocked(note) { onClose() }
                        } label: {
                            Label("Lock", systemImage: "lock")
                        }
                    }
                }
                if hasDraft {
                    ShareLink(item: draft) { Label("Share", systemImage: "square.and.arrow.up") }
                }
                if let note = editing, note.isLive, Pinboard.isNote(note) {
                    Button(role: .destructive) {
                        DSHaptic.tap()
                        deleteAsk = true
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .dsGlyph(.body, weight: .bold)
                    .foregroundStyle(DS.textPrimary)
                    .frame(width: side, height: side)
                    .dsGlassDoor(nil, side: side)
                    .contentShape(Circle())
            }
            .menuStyle(.button)
            .buttonStyle(PressSpring())
            .accessibilityLabel(Text("More"))
            // The row's own dialog, word for word (`NoteDeleteDialog`).
            .confirmationDialog(String(localized: "Delete this note?"), isPresented: $deleteAsk,
                                titleVisibility: .visible) {
                Button(String(localized: "Delete note"), role: .destructive) { deleteThis() }
                Button(String(localized: "Cancel"), role: .cancel) {}
            } message: {
                Text(String(localized: "It stays in Recently deleted for \(NoteTrashRules.keepDays) days."))
            }
        }
    }

    private func file(_ note: Thing, in folder: String?) {
        guard note.isLive else { return }
        Pinboard.file(note, in: folder)
        modelContext.saveHonestly()
        DSHaptic.tap()
        chrome.flash(folder.map { String(localized: "Moved to \($0)") }
                     ?? String(localized: "Removed from folder"))
    }

    /// The Notes room's own delete (`FeedScreen.deleteNote`): archived first,
    /// and a note the archive could not write is not deleted. The page
    /// closes without keeping, or the autosave would write it back.
    private func deleteThis() {
        guard let note = editing, note.isLive, Pinboard.isNote(note) else { return }
        autosave?.cancel()
        saveEdit(note, quiet: true)
        guard NoteTrash.shared.keep(note) else {
            DSHaptic.failure()
            chrome.flash(String(localized: "Couldn't delete the note"), tone: .failure)
            return
        }
        let id = note.id
        editing = nil
        draft = ""
        autosave?.cancel()
        modelContext.delete(note)
        modelContext.saveHonestly()
        SpotlightIndex.remove(ids: [id])
        DSHaptic.tap()
        chrome.flash(String(localized: "Note deleted"),
                     detail: String(localized: "Recoverable for \(NoteTrashRules.keepDays) days"))
        // Written from the +: its thread still says "Kept in Notes".
        chrome.homeAdding = nil
        onClose()
    }

    /// The bar (prd §983): four tools on a capsule and the wide key.
    private var toolBar: some View {
        HStack(spacing: DS.Space.s2) {
            HStack(spacing: 0) {
                formatKey
                checklistDisc
                photoDisc
                linkKey
            }
            .padding(.horizontal, DS.Space.s1)
            // 56, the foot's disc (2026-12-24); it was the agent key's 88.
            .frame(height: AgentWideKey.slimSide)
            // The floating layer's glass (§8: glass on the floating layer
            // only) — the bar floats over the keyboard, as Notes' does.
            .dsGlass(cornerRadius: AgentWideKey.slimSide / 2)
            wideKey
        }
        .padding(.horizontal, DS.Space.s3)
        .padding(.top, DS.Space.s2)
        .padding(.bottom, DS.Space.s3)
    }

    /// Whether the bar's tools take a hand: not while recording, and not
    /// while Stop keeps — a voice note is its audio, and a key that did
    /// nothing would be §83's dead control.
    private var toolsLive: Bool { !isRecording && !stopping }

    /// One of the bar's tools (prd §983): a glyph on the bar's capsule, the
    /// 44pt target, ink when it acts, tertiary when it cannot, the tint when
    /// it is on.
    private func barGlyph(_ name: String, lit: Bool = false, live: Bool) -> some View {
        Image(systemName: name)
            .dsGlyph(.title, weight: .regular)
            .foregroundStyle(!live ? DS.textTertiary : lit ? DS.textPrimary : DS.textSecondary)
            .frame(width: 48, height: AgentWideKey.slimSide)
            .contentShape(Rectangle())
            .animation(DS.Motion.standard, value: lit)
            .animation(DS.Motion.standard, value: live)
            .dsHover()
    }

    /// ATTACH (prd §983, was §982's attach disc): Choose a photo, and Scan a
    /// document where the device has a document camera. Link has its own
    /// key now. With a picture attached, Photo raises Change / Remove rather
    /// than a second picker over the first.
    private var photoDisc: some View {
        Menu {
            Button {
                DSHaptic.tap()
                if picture == nil { pickerOpen = true } else { pictureDialogOpen = true }
            } label: {
                Label(picture == nil ? "Choose a photo" : "Photo on this note",
                      systemImage: "photo")
            }
            if DocumentScan.isSupported {
                Button {
                    DSHaptic.tap()
                    scanOpen = true
                } label: {
                    Label("Scan a document", systemImage: "doc.viewfinder")
                }
            }
            Button {
                DSHaptic.tap()
                sketchOpen = true
            } label: {
                Label(picture == nil ? "Sketch" : "Sketch over it", systemImage: "pencil.and.outline")
            }
        } label: {
            barGlyph("paperclip", live: toolsLive && !isVoiceNote)
        }
        .menuStyle(.button)
        .buttonStyle(PressSpring())
        // A voice note is its audio (§974): no picture joins it.
        .disabled(!toolsLive || isVoiceNote)
        .accessibilityLabel(Text("Attach"))
    }

    /// THE AA KEY (prd §1101, user: "so like user who doesn't know markdown
    /// can make text bold"): the styles Apple Notes' Aa offers, written as the
    /// note's markdown so nobody has to know it — a heading, bold, italic,
    /// strikethrough over the selection (or the next words typed), and the
    /// line as a bulleted or numbered list or a quote. Picking a style the
    /// line already has turns it back to plain words.
    private var formatKey: some View {
        Menu {
            Section {
                Button { editor.lineStyle(.heading) } label: { Label("Heading", systemImage: "textformat.size") }
                Button { editor.lineStyle(.body) } label: { Label("Body", systemImage: "text.alignleft") }
            }
            Section {
                Button { editor.format(.bold) } label: { Label("Bold", systemImage: "bold") }
                Button { editor.format(.italic) } label: { Label("Italic", systemImage: "italic") }
                Button { editor.format(.strike) } label: { Label("Strikethrough", systemImage: "strikethrough") }
            }
            Section {
                Button { editor.lineStyle(.bullet) } label: { Label("Bulleted list", systemImage: "list.bullet") }
                Button { editor.lineStyle(.number) } label: { Label("Numbered list", systemImage: "list.number") }
                Button { editor.lineStyle(.quote) } label: { Label("Quote", systemImage: "text.quote") }
            }
        } label: {
            barGlyph("textformat", live: toolsLive)
        }
        .menuStyle(.button)
        .buttonStyle(PressSpring())
        .disabled(!toolsLive)
        .accessibilityLabel(Text("Format"))
    }

    /// LINK SOMETHING (prd §982), its own key since §983.
    private var linkKey: some View {
        Button {
            DSHaptic.tap()
            linkPickerOpen = true
        } label: {
            barGlyph("link", live: toolsLive)
        }
        .buttonStyle(PressSpring())
        .disabled(!toolsLive)
        .accessibilityLabel(Text("Link something"))
    }

    /// The CHECKLIST key (prd §982): the words' last line becomes an item,
    /// or stops being one — its glyph in the tint while the line being
    /// written is an item. It acts on the words under the title (§983).
    private var checklistDisc: some View {
        Button {
            editor.toggleChecklist()
        } label: {
            barGlyph("checklist", live: toolsLive)
        }
        .buttonStyle(PressSpring())
        .disabled(!toolsLive)
        .accessibilityLabel(Text("Checklist"))
    }

    /// A picked link, written at the editor's cursor (prd §1100) — over the
    /// `[[` that asked for it, when one did.
    private func insertLink(_ title: String) {
        editor.insertLink(title)
    }

    /// The picked picture, pinned to the lead's height and clipped — never
    /// left to report its own size upward (the `scaledToFill`-in-a-ZStack
    /// trap). A tile, so it presses (`PressSpring`) and its tap asks Change or
    /// Remove.
    private func pictureWell(_ picture: NotePicture) -> some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.widget, style: .continuous)
        return Button {
            DSHaptic.selection()
            pictureDialogOpen = true
        } label: {
            Color.clear
                .frame(height: DSRoomChassis.sheetArtHeight)
                .frame(maxWidth: .infinity)
                .overlay {
                    Image(uiImage: picture.image)
                        .resizable()
                        .scaledToFill()
                }
                .clipped()
                .clipShape(shape)
                .contentShape(shape)
                .dsHover()
        }
        .buttonStyle(PressSpring())
        .accessibilityLabel(Text("Photo on this note"))
    }

    /// The one verb available (prd §971), the composer's foot rule applied to
    /// the note: Stop while recording, Done once there are words, else
    /// Record — the voice kind's own waveform, so the key says what it makes.
    /// A quiet Done over an empty field was §83's dead control — it closed and
    /// kept nothing, which the chevron already does.
    ///
    /// **ONE key, never four (prd §973).** The verb changes and the key stays,
    /// so waveform MORPHS to stop (§867's rule for a glyph that changes), and
    /// while Stop keeps — up to a second, the recognizer settling — stop
    /// morphs to a check: the mark a copy leaves on its own disc, here the
    /// mark of a note kept. The toast then says where it went.
    private var wideKey: some View {
        let verb = keyVerb
        let title: String? = switch verb {
            case .stop:     String(localized: "Stop")
            case .done:     String(localized: "Done")
            case .record, .keeping: nil
        }
        let glyph: String? = switch verb {
            case .record:  "waveform"
            case .stop:    "stop.fill"
            case .keeping: "checkmark"
            case .done:    nil
        }
        let spoken: String? = switch verb {
            case .record:  String(localized: "Record a voice note")
            case .keeping: String(localized: "Keeping the voice note")
            case .stop, .done: nil
        }
        return AgentWideKey(title: title, glyph: glyph,
                            tone: (verb == .stop || verb == .keeping) ? .tint : .ink,
                            slim: true, spoken: spoken) {
            switch verb {
            case .record:  DSHaptic.tap(); startRecording()
            case .stop:    DSHaptic.tap(); stopAndKeep()
            case .done:    DSHaptic.tap(); keepAndClose()
            case .keeping: break   // already keeping; the check says so
            }
        }
        .shake(on: refusals)
        .animation(DS.Motion.standard, value: verb)
    }

    // MARK: - Recording

    /// Start recording. The keyboard goes down first: the band draws where
    /// the field stood, and a keyboard over a live mic is two ways to write
    /// at once. The permission asks arrive here, in context.
    private func startRecording() {
        field = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        let capture = voice
        Task { @MainActor in
            await capture.start()
            // Refused — now or on an earlier ask, which iOS does not repeat
            // (prd §973). Without this the tap did nothing you could see or
            // feel; the footnote already names the way to allow it. A shake
            // with its failure buzz, as the connect screens do for a failed
            // proof.
            if capture.phase == .denied {
                refusals += 1
                DSHaptic.failure()
            }
        }
    }

    /// Stop, and keep what was recorded as a VOICE thing under `You`, then
    /// close (or not, when the sheet is already gone).
    ///
    /// Everything the work needs is captured BEFORE the task starts — the
    /// recorder, the store, the two closures — because the disappear path runs
    /// it after the view has left the hierarchy, where reading `@State` hands
    /// back a fresh, idle recorder instead of the live one.
    private func stopAndKeep(closing: Bool = true) {
        guard !stopping else { return }
        stopping = true
        let capture = voice, context = modelContext, land = onLand, close = onClose
        let folder = filingFolder
        Task { @MainActor in
            if let thing = await Self.keepRecording(capture, in: context, folder: folder) { land(thing) }
            if closing { close() }
        }
    }

    /// The recording, kept: the recognizer settles first (its last words,
    /// bounded to a second, prd §972), then `stop(keep: true)` hands over the
    /// transcript and the file. The thing carries the transcript as its words,
    /// the first line as its title, and the audio in its synced field — a
    /// voice note on one phone only is half a feature.
    ///
    /// **The audio is stored ONCE (prd §972).** The store has held voice audio
    /// since the 2026-07-07 move, which read each loose file in and deleted
    /// it; keeping the file as well left a second copy the move never runs
    /// again to clear, and it outlived the note when the note was deleted. The
    /// file goes once its bytes are in the store, and stays only if they could
    /// not be read, so the local player still has something to play.
    ///
    /// Nothing heard and nothing recorded lands nothing.
    @MainActor
    private static func keepRecording(_ voice: VoiceCapture, in context: ModelContext,
                                      folder: String?) async -> Thing? {
        await voice.settle()
        guard let piece = voice.stop(keep: true) else { return nil }
        let words = piece.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        let url = VoiceCapture.audioURL(for: piece.sourceRef)
        let bytes = url.flatMap { try? Data(contentsOf: $0) }
        if bytes != nil, let url { try? FileManager.default.removeItem(at: url) }
        guard !words.isEmpty || (bytes?.isEmpty == false) else {
            if let url { try? FileManager.default.removeItem(at: url) }
            return nil
        }
        let thing = Thing(
            kind: .voice,
            title: words.isEmpty ? String(localized: "Voice note") : IngestSupport.titleLine(words),
            content: words,
            source: NoteSheetSource.keptSource,
            sourceRef: piece.sourceRef)
        thing.audio = bytes
        thing.folder = folder
        // THE SPAN (prd §987): the note starts when the recording did and ends
        // now, so its length is `endAt − capturedAt` — the pair an event uses
        // for when it runs — and the row can say "0:42" with nothing decoded.
        if let bytes, let length = VoiceTranscribe.length(of: bytes) {
            let end = Date.now
            thing.capturedAt = end.addingTimeInterval(-length)
            thing.endAt = end
        }
        context.insert(thing)
        context.saveHonestly()
        SpotlightIndex.index([thing])
        // Its words, read back off the whole file with a time for each
        // (prd §987) — after it lands, so Stop never waits on it.
        Task { @MainActor in await VoiceHeal.settle(thing, in: context) }
        return thing
    }

    // MARK: - Keeping

    /// Keep the words as a note thing — `Capture.thing`'s own shape (a URL is
    /// a link, everything else a note), under the person's own source — then
    /// close. Empty words close and keep nothing.
    private func keepAndClose() {
        // Pulled down mid-recording: the recording is kept, as typed words
        // are — dismiss keeps (§969).
        if isRecording { stopAndKeep(); return }
        autosave?.cancel()
        defer { onClose() }
        if let editing {
            if createdHere {
                // A note this page autosaved into being (prd §1100): emptied,
                // it is taken back out — nothing was kept; else it lands now,
                // with the toast a kept note gets.
                guard hasContent else {
                    if editing.isLive { modelContext.delete(editing); modelContext.saveHonestly() }
                    SpotlightIndex.remove(ids: [editing.id])
                    return
                }
                saveEdit(editing, quiet: true)
                onLand(editing)
                return
            }
            saveEdit(editing)
            return
        }
        guard let thing = makeNote() else { return }
        onLand(thing)
    }

    /// A new note, kept: the words and the picture, filed in the open folder,
    /// its links named. Nil when there is nothing to keep.
    private func makeNote() -> Thing? {
        guard let thing = keptThing() else { return nil }
        thing.previewImageData = picture?.bytes
        thing.folder = filingFolder
        // What the note links (prd §982), so the thing it names shows it
        // under "Points at this".
        thing.wikilinks = NoteLinks.extract(from: thing.content)
        modelContext.insert(thing)
        modelContext.saveHonestly()
        SpotlightIndex.index([thing])
        return thing
    }

    /// SAVE AS YOU TYPE (prd §1100): a beat after the words stop moving, a
    /// kept note takes them (quietly — the toast is for closing), and a new
    /// note with something in it is made, so a page the system closes — a
    /// call, a crash, the app killed — has lost nothing. Never while
    /// recording: a voice note is kept by Stop.
    private func scheduleAutosave() {
        autosave?.cancel()
        autosave = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled, !isRecording, !stopping else { return }
            if let editing {
                saveEdit(editing, quiet: true)
            } else if hasDraft, let made = makeNote() {
                editing = made
                createdHere = true
                openedDraft = draft
                editPictureRead = true
            }
        }
    }

    /// Write the sheet onto the note it opened on (prd §981): the words the
    /// way a new note takes them (`Capture.thing`'s title and tags), the
    /// picture as it now stands. Its day, folder, pin and id are untouched.
    /// Nothing changed saves nothing; nothing left keeps the note as it was.
    private func saveEdit(_ note: Thing, quiet: Bool = false) {
        guard note.isLive else { return }
        let bytes = picture?.bytes ?? (editPictureRead ? nil : note.previewImageData)
        // The checklist's circles back to `- [ ]`, and a scan's words under
        // what was typed (prd §982) — the same body a new note keeps.
        let scanned = scanText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let text = [NoteChecklist.stored(draft).trimmingCharacters(in: .whitespacesAndNewlines), scanned]
            .filter { !$0.isEmpty }.joined(separator: "\n\n")
        guard !text.isEmpty || bytes != nil else { return }
        let wordsMoved = draft != openedDraft || scanText != nil
        guard wordsMoved || bytes != note.previewImageData else { return }
        let sameWords = text == note.content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sameWords || bytes != note.previewImageData else { return }
        if note.kind == .voice {
            // A voice note's words, corrected (prd §1099): its title follows
            // its first words, as a recording's does, and the mark keeps the
            // first full read (`VoiceHeal.rewrite`) from putting the
            // recognizer's words back over yours.
            guard !text.isEmpty else { return }
            note.content = text
            note.title = Self.titled(IngestSupport.titleLine(NoteChecklist.plain(
                text.components(separatedBy: "\n").first ?? text)), body: text)
            note.wikilinks = NoteLinks.extract(from: text)
            if !note.tags.contains(VoiceHeal.handEditedTag) { note.tags.append(VoiceHeal.handEditedTag) }
            note.embedding = nil
        } else if text.isEmpty {
            note.title = String(localized: "Photo")
            note.content = ""
        } else if let made = Capture.thing(from: text) {
            note.title = Self.titled(made.title, body: text)
            note.content = made.content
            note.wikilinks = NoteLinks.extract(from: made.content)
            for tag in made.tags where !note.tags.contains(tag) { note.tags.append(tag) }
        }
        if bytes != note.previewImageData {
            note.previewImageData = bytes
            StoredPixels.forget(note.id)
        }
        if wordsMoved && !createdHere { NoteEdits.stamp(note) }
        modelContext.saveHonestly()
        openedDraft = draft
        SpotlightIndex.index([note])
        CorpusSignal.shared.bump()
        if !quiet { chrome.flash(String(localized: "Saved"), tone: .success) }
    }

    /// The note an Edit disc named, if it is still here and still a note of
    /// yours — a sync may have deleted it between the tap and the raise.
    private static func note(_ id: UUID, in context: ModelContext) -> Thing? {
        var d = FetchDescriptor<Thing>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        guard let found = ((try? context.fetch(d)) ?? []).live.first,
              found.source == NoteSheetSource.keptSource,
              found.kind == .note || found.kind == .voice
        else { return nil }
        return found
    }

    /// The folder a note made now is filed in: the one standing open in the
    /// Notes room (prd §980), read when the note is KEPT — New tapped inside
    /// a folder makes a note in it.
    private var filingFolder: String? {
        chrome.notesScope == .folders ? chrome.notesFolder : nil
    }

    /// The note the words make, or the note a picture alone makes (prd
    /// §974): a picture with nothing written keeps a note titled "Photo",
    /// which is the lede a row needs and nothing the picture does not say.
    /// Nothing written and nothing attached keeps nothing.
    private func keptThing() -> Thing? {
        // The checklist's circles become `- [ ]` (prd §982), and a scan's
        // words go under what was typed.
        let words = NoteChecklist.stored(draft).trimmingCharacters(in: .whitespacesAndNewlines)
        let scanned = scanText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let body = [words, scanned].filter { !$0.isEmpty }.joined(separator: "\n\n")
        if !body.isEmpty, let thing = Capture.thing(from: body) {
            // A note is a note even when it holds a link: `Capture.thing`
            // turns a URL into a link thing for the paste chip's sake, and a
            // link thing would stand outside this room's membership
            // (`Pinboard.isNote`).
            thing.kind = .note
            thing.title = Self.titled(thing.title, body: body)
            return thing
        }
        guard picture != nil else { return nil }
        return Thing(kind: .note, title: String(localized: "Photo"),
                     source: NoteSheetSource.keptSource)
    }
}

extension NoteCaptureSheet {
    /// The words the page opens on (prd §1099). The page's first line IS the
    /// title, so a note whose title is not what its words would make — the
    /// demo's, a note kept with its title apart from its words — opens with
    /// that title as its first line. Without it the page showed the first
    /// words as the title and an empty body, and the next edit wrote the
    /// first words over the title. Decided by the save's own rule, so a note
    /// the page wrote opens exactly as it was written.
    static func editableDraft(_ note: Thing) -> String {
        let words = NoteChecklist.editable(note.content)
        guard note.kind != .voice else { return words }
        let title = note.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return words }
        let text = NoteChecklist.stored(words).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return title == String(localized: "Photo") ? "" : title }
        if let made = Capture.thing(from: text), titled(made.title, body: text) == note.title {
            return words
        }
        return join(title, words)
    }

    /// The title a body makes (prd §982): a list's first item names the note
    /// without its box, and a link in the first line names its thing, not
    /// its brackets.
    static func titled(_ title: String, body: String) -> String {
        var out = title
        let opening = body.components(separatedBy: "\n").first ?? ""
        if NoteChecklist.task(opening) != nil || NoteChecklist.bullet(opening) != nil
            || opening.hasPrefix(NoteEditing.headingMark) || opening.hasPrefix(NoteEditing.quoteMark) {
            out = IngestSupport.titleLine(NoteChecklist.plain(opening))
        }
        return NoteEditing.inlinePlain(out).replacingOccurrences(of: "[[", with: "")
            .replacingOccurrences(of: "]]", with: "")
    }
}

extension NoteCaptureSheet {
    /// A note typed somewhere else (the + on Home), kept as this page keeps
    /// one. Nil when there is nothing to keep.
    static func keep(_ words: String, in context: ModelContext) -> Thing? {
        let body = NoteChecklist.stored(words).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, let thing = Capture.thing(from: body) else { return nil }
        // A note is a note even when it holds a link, as `keptThing` rules.
        thing.kind = .note
        thing.title = titled(thing.title, body: body)
        thing.wikilinks = NoteLinks.extract(from: thing.content)
        context.insert(thing)
        context.saveHonestly()
        SpotlightIndex.index([thing])
        CorpusSignal.shared.bump()
        return thing
    }
}

/// A picture attached to a note being written (prd §974): the bytes the note
/// stores and the bitmap the sheet draws, made once when the picker answers.
struct NotePicture: Equatable {
    let bytes: Data
    let image: UIImage

    /// The picker's bytes, brought to the app's ONE stored picture size —
    /// `ImportMedia.thumbnail(data:)`, the 480pt / q0.7 JPEG every other
    /// `previewImageData` writer makes — decoded off the main actor. A
    /// picture that will not decode attaches nothing.
    static func prepared(_ raw: Data) async -> NotePicture? {
        guard let bytes = await ImportMedia.thumbnail(data: raw),
              let image = UIImage(data: bytes) else { return nil }
        return NotePicture(bytes: bytes, image: image)
    }

    #if DEBUG
    /// A drawn picture for `-notePicture YES`: a two-colour gradient at the
    /// stored size, so the sweep sees the well, the disc's state and the kept
    /// note's row without a photo library to pick from.
    static func drawnSample() -> NotePicture? {
        let size = CGSize(width: 480, height: 320)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let colors = [UIColor.systemPink.cgColor, UIColor.systemIndigo.cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: colors, locations: [0, 1]) {
                ctx.cgContext.drawLinearGradient(
                    gradient, start: .zero,
                    end: CGPoint(x: size.width, y: size.height), options: [])
            }
        }
        guard let bytes = image.jpegData(compressionQuality: 0.7) else { return nil }
        return NotePicture(bytes: bytes, image: image)
    }
    #endif
}

/// The note sheet's two triggers on `RootShell` (prd §969): the Notes room's
/// New tile (`ShellChrome.newNote`, a counter that is the tap) and the
/// `-openNote YES` hook at mount. One modifier, because `RootShell`'s body
/// chain is at the type-checker's edge and two more modifiers tipped it.
struct NoteSheetHooks: ViewModifier {
    let newNote: Int
    /// Handed in: this sits above the `.environment(chrome)` RootShell's
    /// children get.
    let chrome: ShellChrome

    func body(content: Content) -> some View {
        content
            .onChange(of: newNote) { _, _ in
                // A page already up is not rebuilt, so its `onAppear` would
                // never consume a second request — and the next New would
                // open that note (prd §1099). The page standing keeps the hand.
                guard !chrome.noteOpen else {
                    chrome.noteToEdit = nil
                    chrome.noteFocusOnOpen = true
                    chrome.noteVoiceOnOpen = false
                    return
                }
                withAnimation(DS.Motion.standard) { chrome.noteOpen = true }
            }
            #if DEBUG
            // `-noteType "…"` raises the sheet after `-noteTypeDelay` seconds
            // (default 2.5), so a recording opens on the room first.
            .task {
                guard UserDefaults.standard.string(forKey: "noteType") != nil else { return }
                let set = UserDefaults.standard.double(forKey: "noteTypeDelay")
                let delay = set > 0 ? set : 2.5
                try? await Task.sleep(for: .seconds(delay))
                withAnimation(DS.Motion.standard) { chrome.noteOpen = true }
            }
            #endif
            .onAppear {
                if UserDefaults.standard.bool(forKey: "openNote") {
                    NSLog("[Casberi] openNote: raised")
                    chrome.noteOpen = true
                }
            }
    }
}

/// The note page (prd §969): the page's ground and the sheet, closed and
/// kept through the shell. One view for its two hosts: `RootShell`'s layer,
/// and the cover a sheet raises over itself (`noteCover`).
struct NotePageLayer: View {
    let chrome: ShellChrome

    var body: some View {
        ZStack {
            DS.page.ignoresSafeArea()
            NoteCaptureSheet(onClose: {
                withAnimation(DS.Motion.standard) { chrome.noteOpen = false }
            }, onLand: { thing in
                chrome.flash(String(localized: "Kept in Notes"), tone: .success)
                chrome.flight = ShellChrome.Flight(kind: thing.kind, title: thing.title)
                // Notes turns to the pick that lists it; an open folder
                // took it in and stays.
                if chrome.notesFolder == nil {
                    withAnimation(DS.Motion.standard) {
                        chrome.notesScope = .holding(voice: thing.kind == .voice)
                    }
                }
            })
        }
    }
}

/// WHERE THE NOTE PAGE RISES (user, 2026-10-10: "you click new and it opens
/// behind the screen"). The shell's layer sits under any sheet, so while the
/// route's sheet stands it hosts the page as a full-screen cover; the layer
/// only when none stands.
enum NoteHost {
    @MainActor
    static func sheetStands(chrome: ShellChrome, route: HomeRoute) -> Bool {
        if case .node = route.sheet { return true }
        // The + raises a note over its own thread.
        if chrome.homeAdding != nil { return true }
        return false
    }
}

extension View {
    /// The note page over this sheet while `hosted` (see `NoteHost`). `wrap`
    /// re-injects what the sheet's own environment cannot hand a cover.
    /// A Fileverse doc's page (prd §1346) rises the same way, for the same
    /// reason: a layer in the shell would open under the sheet.
    func noteCover<Wrapped: View>(_ chrome: ShellChrome, when hosted: Bool,
                                  @ViewBuilder wrap: @escaping (AnyView) -> Wrapped) -> some View {
        fullScreenCover(isPresented: Binding(get: { hosted && chrome.noteOpen },
                                             set: { if !$0 { chrome.noteOpen = false } })) {
            wrap(AnyView(NotePageLayer(chrome: chrome))).environment(chrome)
                .modifier(PadPhoneColumn())
        }
    }
}

/// WHEN A NOTE WAS LAST CHANGED BY HAND (prd §1100), for the page's date
/// line. A fact on the note (`ThingFact.Action.edited`, its value ISO 8601)
/// rather than a new `Thing` property, which would be a CloudKit schema ship
/// of its own; it syncs with the note, and no surface draws it as a row.
enum NoteEdits {
    static let label = "Edited"

    static func edited(_ thing: Thing) -> Date? {
        guard thing.isLive else { return nil }
        return thing.factList.first { $0.action == .edited }
            .flatMap { ISO8601DateFormatter().date(from: $0.value) }
    }

    @MainActor
    static func stamp(_ thing: Thing, at date: Date = .now) {
        guard thing.isLive else { return }
        var facts = thing.factList.filter { $0.action != .edited }
        facts.append(ThingFact(label, ISO8601DateFormatter().string(from: date), .edited))
        thing.facts = facts.map(\.encoded)
    }
}
