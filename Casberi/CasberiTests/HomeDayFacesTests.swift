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

/// How Home's places fill in round Transactions' square, with no hole.
final class HomeWidgetShapeTests: XCTestCase {
    func testAnOddPlaceTakesItsOwnRow() {
        let rows = HomeWidgetShape.rows([1, 2, 3])
        XCTAssertEqual(rows.beside, [1, 2])
        XCTAssertEqual(rows.under, [[3]])
    }

    func testFourStandAsPairsAndTwoLeaveNothingUnder() {
        XCTAssertEqual(HomeWidgetShape.rows([1, 2, 3, 4]).under, [[3, 4]])
        XCTAssertTrue(HomeWidgetShape.rows([1, 2]).under.isEmpty)
    }
}
