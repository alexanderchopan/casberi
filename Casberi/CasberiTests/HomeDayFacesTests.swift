import XCTest
@testable import Casberi

/// Who stands across from Home's day figure (`HomeDayFace.pick`).
final class HomeDayFacesTests: XCTestCase {
    private func face(_ name: String, _ pictured: Bool) -> HomeDayFace {
        HomeDayFace(name: name, mark: .shop(name), pictured: pictured)
    }

    func testLogosLeadLettersAndKeepTheirOrder() {
        let picked = HomeDayFace.pick([face("Blue Bottle", true), face("Trader Joe's", false), face("Whole Foods", true)])
        XCTAssertEqual(picked.map(\.name), ["Blue Bottle", "Whole Foods", "Trader Joe's"])
    }

    func testOnePerNameAndThreeAtMost() {
        let picked = HomeDayFace.pick([face("A", true), face("a", true), face("B", true), face("C", true), face("D", true)])
        XCTAssertEqual(picked.map(\.name), ["A", "B", "C"])
    }

    func testLettersAloneStillStand() {
        let picked = HomeDayFace.pick([face("Corner shop", false), face("Gym", false)])
        XCTAssertEqual(picked.map(\.name), ["Corner shop", "Gym"])
    }
}

/// Which column each of Home's places stands in (2b, 2026-12-17).
final class HomeWidgetShapeTests: XCTestCase {
    func testFollowingLeadsTheNarrowColumnAndTheWatchlistTakesTheRow() {
        let c = HomeWidgetShape.columns([.roundUps, .spending, .threats, .following, .watchlist])
        XCTAssertEqual(c.lead, [.activity, .roundUps])
        XCTAssertEqual(c.side, [.following, .threats])
        XCTAssertEqual(c.across, [.watchlist])
    }

    func testWithoutFollowingTheWatchlistTakesItsPlace() {
        let c = HomeWidgetShape.columns([.spending, .threats, .watchlist])
        XCTAssertEqual(c.lead, [.activity])
        XCTAssertEqual(c.side, [.watchlist, .threats])
        XCTAssertTrue(c.across.isEmpty)
    }

    func testStatementIsNeverAColumn() {
        let c = HomeWidgetShape.columns([.spending])
        XCTAssertEqual(c.lead, [.activity])
        XCTAssertTrue(c.side.isEmpty)
    }
}
