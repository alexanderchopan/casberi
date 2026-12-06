import Foundation
import Testing
@testable import Casberi

/// **Every app page says what it reads** (user, 2026-12-06). A catalogue app
/// with no line draws a page that says nothing about what it takes, which is
/// what the line exists to end; a line for an app that left the catalogue is
/// copy no screen draws.
@MainActor
struct AppReadsTests {
    @Test func everyCatalogueAppHasALine() {
        let missing = BridgeCatalog.allOffers.map(\.name).filter { AppReads.line(for: $0) == nil }
        #expect(missing.isEmpty, "No reads line: \(missing)")
    }

    @Test func noLineOutlivesItsApp() {
        let offered = Set(BridgeCatalog.allOffers.map(\.name))
        let stale = AppReads.names.filter { !offered.contains($0) }
        #expect(stale.isEmpty, "Reads line for an app not in the catalogue: \(stale)")
    }
}
