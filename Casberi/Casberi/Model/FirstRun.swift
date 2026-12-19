import SwiftUI
import SwiftData

/// **HAS THIS PERSON ADDED ANYTHING YET (prd §1365 item 3).** The answer the
/// Feed's box reads (`StartWaysIn`), so "Start with any of these" gives way
/// the moment anything is added. Library's box read it too until that box was
/// deleted (2026-10-30).
///
/// The eight kinds Library counted. A card arrives through its app, so the
/// apps term holds it.
@MainActor @Observable
final class FirstRun {
    static let shared = FirstRun()

    /// The people in Addresses other than you: they can't be read in a body
    /// (§628), so a screen's task reads them here.
    private(set) var people = 0

    /// Reads what a body cannot, and the readings the other kinds keep. On a
    /// screen's task, never in a body.
    func refresh(_ context: ModelContext) async {
        await SubscriptionsReading.shared.refresh(context)
        for room in Following.Room.allCases { FollowingReading.shared.refresh(room, context: context) }
        people = ContactIndexSources.rebuild(context: context)
            .filter(ContactIndexSources.isListed).count
    }

    /// Nothing added: no app (Markets is a place, not an app, prd §1123),
    /// nothing followed, nobody, no subscription, no address.
    func isEmpty(bridges: BridgeStore) -> Bool {
        #if DEBUG
        // `-firstRunPreview YES`: draw the first run on a machine that has
        // apps connected (bridges live in defaults, which no scratch store
        // empties), so the Mac's start box can be seen (prd §1742).
        if UserDefaults.standard.bool(forKey: "firstRunPreview") { return true }
        #endif
        return bridges.bridges.allSatisfy {
            $0.status == .paused || BridgeCatalog.category(forSource: $0.name) == HomeScope.markets
        }
            && [Following.Room.reading, .media].allSatisfy { FollowingReading.shared.items(for: $0).isEmpty }
            && people == 0
            && SubscriptionsReading.shared.items.isEmpty
            // Your own account is made on the Wallet's first open (prd
            // §1741), so it is not something you added: the Feed's box stays.
            && WalletStore.shared.addresses.allSatisfy { YourAccountDemo.isYours($0.address) }
    }
}
