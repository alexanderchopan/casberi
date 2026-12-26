import Foundation
import SwiftData
import Testing
@testable import Casberi

/// The wallet pass's two store reads. A query the store cannot run answers
/// with nothing and no error, and a pass that finds nothing lands every row a
/// second time, so both are run here on a real store.
struct IngestReadsTests {

    @MainActor private func store() throws -> ModelContainer {
        let container = try ModelContainer(
            for: Thing.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        for i in 0..<950 {
            let t = Thing(kind: .link, title: "\(i)", source: "Wallet", sourceRef: "wallet:\(i)")
            t.content = "content \(i)"
            container.mainContext.insert(t)
        }
        container.mainContext.insert(Thing(kind: .link, title: "unnamed", source: "Wallet"))
        container.mainContext.insert(Thing(kind: .link, title: "other", source: "Stripe", sourceRef: "wallet:3"))
        try container.mainContext.save()
        return container
    }

    @Test @MainActor func healReadsOnlyTheRowsAskedFor() throws {
        let container = try store()
        defer { withExtendedLifetime(container) {} }
        // Past two batches, with one asked twice and one that is not there.
        let asked = (0..<900).map { "wallet:\($0)" } + ["wallet:3", "wallet:none"]
        let found = IngestSupport.things(container.mainContext, source: "Wallet", among: asked)
        #expect(found.count == 900)
        #expect(found["wallet:899"]?.title == "899")
        #expect(found["wallet:3"]?.source == "Wallet")
        #expect(found["wallet:900"] == nil)
        #expect(IngestSupport.things(container.mainContext, source: "Wallet", among: []).isEmpty)
    }

    @Test @MainActor func oneReadGivesBothDedupeTables() throws {
        let container = try store()
        defer { withExtendedLifetime(container) {} }
        let both = IngestSupport.existingRefsAndContent(container.mainContext, source: "Wallet")
        #expect(both.refs.count == 950)
        #expect(both.refs == IngestSupport.existingSourceRefs(container.mainContext, source: "Wallet"))
        #expect(both.content.contains("content 949"))
    }
}
