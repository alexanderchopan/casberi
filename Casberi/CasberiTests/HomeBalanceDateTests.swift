import XCTest
@testable import Casberi

/// What may date Home's whole balance (2026-12-16).
@MainActor
final class HomeBalanceDateTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_797_000_000)

    private func place(_ id: String, hoursOld: Double, dates: Bool = true) -> FeedScreen.HomePlace {
        var p = FeedScreen.HomePlace(id: id, name: id, usd: 10)
        p.readAt = now.addingTimeInterval(-hoursOld * 3_600)
        p.staleAfter = 3_600
        p.datesBalance = dates
        return p
    }

    func testTacitKeepsItsDateOnItsRow() {
        let tacit = place("tacit", hoursOld: 10, dates: false)
        XCTAssertNotNil(tacit.stale(now: now))
        XCTAssertNil(FeedScreen.datingBalance([tacit], now: now))
    }

    func testAPlaceAPullReadsStillDatesTheBalance() {
        let places = [place("tacit", hoursOld: 10, dates: false), place("railgun", hoursOld: 2), place("aztec", hoursOld: 3)]
        XCTAssertEqual(FeedScreen.datingBalance(places, now: now)?.id, "aztec")
        XCTAssertNil(FeedScreen.datingBalance([place("railgun", hoursOld: 0.5)], now: now))
    }
}

/// The day's percent under the balance (2026-12-16).
@MainActor
final class HomeDayChangeTests: XCTestCase {
    private func entry(_ symbol: String, _ usd: Double, privately: Bool = false, counted: Bool = true) -> HoldingsAssets.Entry {
        HoldingsAssets.Entry(symbol: symbol, place: "x", usd: usd, counted: counted, privately: privately)
    }

    func testEachSideCountsItsOwnTokens() throws {
        // TAC halved today; ETH gained a quarter.
        let held = [entry("TAC", 50, privately: true), entry("ETH", 125), entry("ETH", 900, privately: true, counted: false)]
        let moves = [HoldingMoves.key("TAC"): -0.5, HoldingMoves.key("ETH"): 0.25]
        let day = { FeedScreen.homeDayChange(held, apps: 100, lens: $0, moves: moves) }
        XCTAssertEqual(try XCTUnwrap(day(.privately)), -0.5, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(day(.publicly)), 0.25, accuracy: 1e-9)
        // 275 now, 300 a day ago: what apps hold stands flat.
        XCTAssertEqual(try XCTUnwrap(day(.all)), 275.0 / 300 - 1, accuracy: 1e-9)
    }

    func testNoPriceReadSaysNothing() {
        XCTAssertNil(FeedScreen.homeDayChange([entry("TAC", 50)], apps: 0, lens: .all, moves: [:]))
    }
}
