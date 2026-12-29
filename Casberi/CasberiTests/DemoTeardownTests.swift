import Foundation
import Testing
@testable import Casberi

/// **Every demo row leaves with the demo** (2026-10-15). Exit removes the
/// demo's rows by their `sourceRef` prefix (`DemoSeedAll.refPrefixes`), and a
/// row poured under a prefix missing from that list outlives Exit on a real
/// person's Feed. Found walking a first run: the Instagram, TikTok and Threads
/// demo notices ("tomas replied…") stood on the Feed of someone who had only
/// connected Bluesky.
/// `@MainActor`: `DemoSeedAll.rooms()` reaches main-only demo state
/// (`flaggedMoves()` asserts it), and a test off it traps.
@MainActor
struct DemoTeardownTests {

    @Test func everyDemoRowWearsAPrefixExitRemoves() {
        let stray = DemoSeedAll.rooms()
            .filter { thing in
                guard let ref = thing.sourceRef else { return true }
                return !DemoSeedAll.refPrefixes.contains { ref.hasPrefix($0) }
            }
            .map { "\($0.source): \($0.sourceRef ?? "no ref") — \($0.title)" }
        #expect(stray.isEmpty, "demo rows Exit would leave behind:\n\(stray.prefix(20).joined(separator: "\n"))")
    }
}

/// **The demo pours no notes of yours.** Note writing is gone, so a new
/// account can hold none; a demo that poured sixteen drew a Notes row on Home
/// that no new account sees. Every pour goes through `DemoCorpus.pours`.
@MainActor
struct DemoNotesTests {

    @Test func noNoteOfYoursIsPoured() {
        UserDefaults.standard.removeObject(forKey: "demoNotes")
        let table = DemoSeedAll.rooms()
        // The table still holds them, for the checks that walk the notes pages.
        #expect(table.contains { Pinboard.isNote($0) })
        let poured = table.filter(DemoCorpus.pours)
        #expect(!poured.contains { Pinboard.isNote($0) })
        #expect(poured.count == table.count - table.filter { Pinboard.isNote($0) }.count)
    }

    @Test func aCheckCanAskForThem() {
        UserDefaults.standard.set(true, forKey: "demoNotes")
        defer { UserDefaults.standard.removeObject(forKey: "demoNotes") }
        let table = DemoSeedAll.rooms()
        #expect(table.filter(DemoCorpus.pours).count == table.count)
    }
}
