import Foundation
import SwiftData
import Testing
@testable import Casberi

/// The two launch reads moved off the corpus on 2026-12-09, run against a
/// real store: a `#Predicate` that compiles can still fail at run time
/// (the `tags.contains` crash), so each is fetched, not just built.
@MainActor
struct LaunchReadsTests {

    private static func row(_ source: String, _ ref: String?, title: String = "t",
                            at: Date = .now) -> Thing {
        Thing(kind: .link, title: title, content: "c",
              source: source, capturedAt: at, sourceRef: ref)
    }

    private static func store(_ rows: [Thing]) throws -> ModelContainer {
        let container = try ModelContainer(
            for: Thing.self,
            // On disk, as the app's store is: an in-memory store gives a
            // second context no connection to read through.
            configurations: ModelConfiguration(url: FileManager.default.temporaryDirectory
                .appendingPathComponent("launch-reads-\(UUID().uuidString).store")))
        for row in rows { container.mainContext.insert(row) }
        try container.mainContext.save()
        return container
    }

    /// The batch read answers what the whole-corpus set answered for the
    /// same refs, across sources, and nothing outside the batch.
    @Test func batchReadMatchesTheCorpusSet() throws {
        let container = try Self.store([
            Self.row("GitHub", "gh:1"), Self.row("Work", "gh:2"),
            Self.row("RSS", "rss:9"), Self.row("You", nil),
        ])
        let context = container.mainContext
        let batch = ["gh:1", "gh:2", "gh:3"]
        let scoped = IngestSupport.existingSourceRefs(context, among: batch)
        let whole = IngestSupport.existingSourceRefs(context).intersection(batch)
        #expect(scoped == whole)
        #expect(scoped == ["gh:1", "gh:2"])
        #expect(IngestSupport.existingSourceRefs(context, among: []).isEmpty)
    }

    /// The dedupe, read off the main thread, still collapses a doubled ref
    /// to its oldest row and keeps everything else.
    @Test func dedupeKeepsTheOldest() async throws {
        let old = Date(timeIntervalSinceNow: -100)
        let keep = Self.row("GitHub", "gh:1", title: "first", at: old)
        let container = try Self.store([
            keep, Self.row("GitHub", "gh:1", title: "second"),
            Self.row("GitHub", "gh:2"),
        ])
        let context = container.mainContext
        let defaults = UserDefaults.standard
        let was = defaults.object(forKey: "icloud.sync")
        defaults.set(true, forKey: "icloud.sync")
        defer { defaults.set(was, forKey: "icloud.sync") }
        await SyncReconcile.dedupeBySourceRef(context: context)
        let left = try context.fetch(FetchDescriptor<Thing>())
        #expect(left.count == 2)
        #expect(left.contains { $0.sourceRef == "gh:1" && $0.title == "first" })
    }

    /// GitHub's watch lists read only their own rows, by ref prefix, and
    /// still find every one (an optional ref with `starts(with:)` inside a
    /// `#Predicate` had no precedent here).
    @Test func gitHubWatchesReadByPrefix() throws {
        let container = try Self.store([
            Self.row("GitHub", "gh:watchrepo:a/b"), Self.row("GitHub", "gh:watchuser:ana"),
            Self.row("GitHub", "gh:event:1"), Self.row("GitHub", nil),
            Self.row("Work", "gh:watchrepo:x/y"),
        ])
        let context = container.mainContext
        #expect(GitHubRepoWatch.watchedRepos(context: context) == ["a/b"])
        #expect(GitHubPersonWatch.watchedPeople(context: context) == ["ana"])
    }
}
