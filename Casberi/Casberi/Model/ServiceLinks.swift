import Foundation
import Observation
import SwiftData

/// **THE DOORS BETWEEN A SERVICE'S PAGES**, as last read: the app you added
/// (its account page) and the plan you pay for (the Wallet's
/// `SubscriptionSheet`). Which of them are the same service is
/// `ServiceIdentity`'s answer alone; this is its READING half.
///
/// It reads through the Wallet tile's own reading (`SubscriptionsReading`),
/// never a second reader, and from a `.task`, never a body (prd §628). A
/// sheet reads the dictionaries below, which are plain memory.
///
/// **A door is drawn only when its destination exists right now (prd §83).**
/// `Link.app` is set only for an app that is connected AND has landed
/// something, so "Open Linear" never opens an empty page.
@Observable
@MainActor
final class ServiceLinks {
    static let shared = ServiceLinks()

    struct Link: Equatable {
        /// That app's `Thing.source`, when it is connected and holds a row.
        var app: String?
        var planID: String
    }

    /// By a paid plan's id.
    private(set) var byPlan: [String: Link] = [:]
    /// By a catalogue app's name, for its account page. Only an app with ONE
    /// plan is here.
    private(set) var byOffer: [String: Link] = [:]

    private init() {}

    /// The catalogue as `ServiceIdentity` reads it: every offer's name, and
    /// the hosts its bridge reaches (`NetworkReach`, by the same name).
    nonisolated static let catalogue: ServiceIdentity.Catalogue = {
        var hosts: [String: [String]] = [:]
        for endpoint in NetworkReach.endpoints { hosts[endpoint.service, default: []] += endpoint.hosts }
        return ServiceIdentity.Catalogue(offers: BridgeCatalog.allOffers.map(\.name), hosts: hosts)
    }()

    /// Re-read the Wallet's subscriptions, then join them to the catalogue.
    /// `seats` is the names of the apps connected now (`BridgeStore.bridges`).
    func refresh(_ context: ModelContext, seats: [String]) async {
        await SubscriptionsReading.shared.refresh(context)
        let plans = SubscriptionsReading.shared.items
            .map { ServiceIdentity.Plan(id: $0.id, name: $0.name, site: $0.site) }
        let connected = Set(seats)
        var feeds: [String: Bool] = [:]
        func app(_ offer: String?) -> String? {
            guard let offer, connected.contains(offer) else { return nil }
            if feeds[offer] == nil { feeds[offer] = Self.holdsARow(offer, context: context) }
            return feeds[offer] == true ? offer : nil
        }
        var plansOut: [String: Link] = [:], offersOut: [String: Link] = [:]
        for plan in plans {
            let offer = ServiceIdentity.offer(forPlan: plan.name, in: Self.catalogue)
            let link = Link(app: app(offer), planID: plan.id)
            plansOut[plan.id] = link
            if let offer, ServiceIdentity.plan(forOffer: offer, plans: plans, in: Self.catalogue) == plan.id {
                offersOut[offer] = link
            }
        }
        if plansOut != byPlan { byPlan = plansOut }
        if offersOut != byOffer { byOffer = offersOut }
    }

    /// Whether anything has landed under this source: the door's feed exists.
    private static func holdsARow(_ source: String, context: ModelContext) -> Bool {
        var d = FetchDescriptor<Thing>(predicate: #Predicate { $0.source == source },
                                       sortBy: [SortDescriptor(\Thing.capturedAt, order: .reverse)])
        d.fetchLimit = 5
        d.propertiesToFetch = [\.id, \.source]
        return !((try? context.fetch(d)) ?? []).live.isEmpty
    }
}
