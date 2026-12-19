import Foundation
import SwiftData
import Testing
@testable import Casberi

/// The money-only sweep (2026-12-19). The store mirrors to CloudKit, so a
/// name too many deletes a person's own rows on every device with no undo.
struct CutAppSweepTests {

    /// What the sweep must never take: the person's own rows and the kept apps'.
    private static let kept = ["You", "Voice", "Reading", "Media", "Shortcuts",
                               "Wallet", "Walletbeat", "Contacts", "Peer",
                               "ENS", "ETHBEAT", "Stripe", "Polar",
                               "Dodo Payments", "App Store Connect",
                               "Gemini Exchange"]

    private static let cut = ["Photos", "Calendar", "Reminders", "Gmail",
                              "Claude", "Gemini", "GitHub", "Telegram", "X",
                              "Files", "RSS", "NerdWallet", "Your own model"]

    @Test @MainActor func cutRowsGoAndKeptRowsStay() throws {
        let container = try ModelContainer(
            for: Thing.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true,
                                               cloudKitDatabase: .none))
        // A released container takes its store with it.
        defer { withExtendedLifetime(container) {} }
        let context = container.mainContext
        for source in Self.kept + Self.cut {
            context.insert(Thing(kind: .link, title: source, source: source,
                                 sourceRef: "test:\(source)"))
        }
        try context.save()

        let gone = SourceRename.sweepRetiredSeats(context: context,
                                                  store: BridgeStore(bridges: []))

        let left = try context.fetch(FetchDescriptor<Thing>()).map(\.source)
        #expect(gone == Self.cut.count)
        #expect(Set(left) == Set(Self.kept))
        #expect(left.count == Self.kept.count)
    }

    @Test func noOfferedAppIsSwept() {
        let offered = Set(BridgeCatalog.allOffers.map(\.name))
        #expect(SourceRename.droppedSources.intersection(offered).isEmpty)
        #expect(SourceRename.droppedSources.isDisjoint(with: Self.kept))
    }
}
