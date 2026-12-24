import Foundation
import Testing
@testable import Casberi

/// **Whose refusal a 401/403 is**.
///
/// `BridgeHealth` files a refusal under the seat `NetworkReach` names, and
/// every reader asks by the catalog name. A wrong answer renders as nothing at
/// all: a refused Stripe key reading "Reading", or a working Wallet reading
/// "Needs reconnecting" because a public file gateway said 403.
@Suite(.serialized)
struct BridgeHealthAttributionTests {

    private static let seats = ["Stripe", "Polar", "Wallet", "Walletbeat", "ETHBEAT"]

    private func clean() {
        (Self.seats + ["stripe", "polar"]).forEach(BridgeHealth.forget)
    }

    @Test func anIdSpelledBridgeIsFiledUnderItsCatalogName() {
        clean(); defer { clean() }
        BridgeHealth.record(host: "api.stripe.com", status: 401, named: nil)
        BridgeHealth.record(host: "api.polar.sh", status: 403, named: nil)
        #expect(BridgeHealth.needsReconnect("Stripe") != nil)
        #expect(BridgeHealth.needsReconnect("Polar") != nil)
        #expect(BridgeHealth.needsReconnect("stripe") == nil)
    }

    @Test func aKeylessRiderIsNeverTheSeatsRefusal() {
        clean(); defer { clean() }
        BridgeHealth.record(host: "shield.human.tech", status: 403, named: nil)
        BridgeHealth.record(host: "app.passport.xyz", status: 403, named: nil)
        BridgeHealth.record(host: "gateway.pinata.cloud", status: 403, named: nil)
        #expect(BridgeHealth.needsReconnect("Wallet") == nil)
    }

    @Test func aClaimSettlesASharedHost() {
        clean(); defer { clean() }
        // Walletbeat and ETHBEAT both read GitHub's raw host; the caller's
        // claim says whose refusal it was.
        BridgeHealth.record(host: "raw.githubusercontent.com", status: 401, named: "ETHBEAT")
        #expect(BridgeHealth.needsReconnect("ETHBEAT") != nil)
        #expect(BridgeHealth.needsReconnect("Walletbeat") == nil)
    }

    @Test func aClaimTheRegistryDoesNotConfirmIsNotBelieved() {
        clean(); defer { clean() }
        // ETHBEAT does not list Shield's host, so the host's own answer — a
        // keyless rider — stands.
        BridgeHealth.record(host: "shield.human.tech", status: 403, named: "ETHBEAT")
        #expect(BridgeHealth.needsReconnect("ETHBEAT") == nil)
        #expect(BridgeHealth.needsReconnect("Wallet") == nil)
    }

    @Test func oldIdRecordsMoveAndTheNameWins() {
        clean(); defer { clean() }
        BridgeHealth.record(host: "api.stripe.com", status: 200, named: nil)
        BridgeHealth.rename("Stripe", to: "stripe")   // as a build from before one-name seats filed it
        BridgeHealth.adoptCatalogNames(["stripe": "Stripe"])
        #expect(BridgeHealth.record(for: "Stripe")?.lastOK != nil)
        #expect(BridgeHealth.record(for: "stripe") == nil)

        BridgeHealth.record(host: "api.stripe.com", status: 401, named: nil)
        BridgeHealth.record(host: "api.stripe.com", status: 200, named: nil)
        BridgeHealth.rename("Stripe", to: "stripe")
        BridgeHealth.record(host: "api.stripe.com", status: 401, named: nil)
        BridgeHealth.adoptCatalogNames(["stripe": "Stripe"])
        // The name's own record stood; the stray was dropped.
        #expect(BridgeHealth.needsReconnect("Stripe") != nil)
        #expect(BridgeHealth.record(for: "stripe") == nil)
    }
}
