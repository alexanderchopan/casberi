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
