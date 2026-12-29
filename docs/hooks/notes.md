# Notes — hooks and rulings

Moved verbatim from `docs/hooks/index.md` on 2026-12-11, when the rule sheet
reached its 100KB budget. The index keeps one line pointing here.

- **Casberi takes no new notes.** The page you wrote on, its editor, recording, the sketch and the scanner are deleted, with every door that raised them (the Notes page's New, Home's list, the widget, the Control Center buttons, the shortcut, the deep link). Notes already written list in the room and open on the thing sheet, with Share and Lock at its foot; `note-folders-selftest.sh` holds that nothing writes one. Entries below that describe writing are history.
- **The note takes a checklist you tick, a scan, a link, a Quick Note and a lock that seals its words under an iCloud Keychain key (`note-checklist-selftest.sh`)** → docs/hooks/system.md
- **Notes, toward Apple: the room previews a note of yours (`NotePreview`), the long press holds Move, Lock, Share, Delete (Pin went), a written note of yours is a page with Share · Lock · Edit at its foot and no dial, and writing is a page — title over words, four tools on one glass capsule over the keyboard.** Copy and Translate are the system's on selected words
- `-voiceNoteFile <audio path>` `-voiceHealProbe YES` — keep a voice note from a file (the sim has no mic) and read it back; a `<path>.timeline.json` beside it (a `VoiceTimeline` built on a Mac) stands in for the read, because the SIMULATOR CANNOT INSTALL the iOS 26 speech model (measured). The player's length, playhead, speeds and lit words are the voice player's ruling → docs/hooks/system.md
- **Highlights: Keep in every reading body's selection menu (`KeepableText`); a highlight is a note of yours, `sourceRef` `highlight:<origin id>` (`Model/Highlight.swift`)** → docs/hooks/system.md
- **A Notes folder shares as one card: Share leads the folder's long press; `FolderShareCard` draws five rows under the name, the true count in the eyebrow, the list as the share's words**
- **A checklist item rings: hold it for Remind me (`NoteRemindTray`), the reminder is the app's own in a list named Casberi (`NoteReminders`, a `.reminder` fact on the note), a tick completes it; the 2026-07-25 "we don't write" ruling is amended for THIS reminder only, and the Reminders usage string says so**
- **A voice note's card carries the player's 32 bars and its length, and the recording rides the share as a second item (`ShareCardPart.audio`, `VoiceEnvelope`)**
- **"Voice" is not a source, a seat or a room.** Every voice note is `You`; `SourceRename.sweepVoice` converges stragglers at every launch (never a migration), and `category-fold-selftest.sh`/`category-order-selftest.sh`/`note-sheet-selftest.sh` fail if the name returns
