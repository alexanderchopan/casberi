import XCTest
@testable import Casberi

/// Home's list: one row open at a time, and shut once you come back to the app.
@MainActor
final class HomeChatTests: XCTestCase {
    private let chat = HomeChat.shared

    override func setUp() async throws { await MainActor.run { chat.end() } }
    override func tearDown() async throws { await MainActor.run { chat.end() } }

    func testOneRowIsOpenAtATime() {
        chat.open(.watchlist)
        chat.open(.risks)
        XCTAssertEqual(chat.openRow, .risks)
        XCTAssertEqual(chat.trail.count, 1)
        chat.open(.risks)
        XCTAssertNil(chat.openRow, "tapped again, a row shuts itself")
    }

    func testTheRowOpenedTwiceLandsTwice() {
        chat.open(.risks)
        let first = chat.latest
        chat.open(.risks)
        chat.open(.risks)
        XCTAssertNotEqual(chat.latest, first)
        XCTAssertEqual(chat.latest?.target, HomeChat.Row.risks.id)
    }

    func testAnOpenRowStaysWhereItWasTapped() {
        chat.open(.earned(HomeChat.thisMonth()))
        XCTAssertEqual(chat.openRow, .earned)
        XCTAssertEqual(chat.latest?.inPlace, true)
    }

    func testComingBackToTheAppShutsWhatWasOpen() {
        let tops = chat.tops
        chat.end()
        XCTAssertEqual(chat.tops, tops, "nothing open, so Home stays where you left it")
        chat.open(.risks)
        chat.end()
        XCTAssertTrue(chat.turns.isEmpty)
        XCTAssertEqual(chat.tops, tops + 1)
    }

    func testBackReturnsToTheRowAPageWasOpenedFrom() {
        chat.open(.watchlist)
        chat.leaving(.watchlist)
        XCTAssertEqual(chat.returning, HomeChat.Row.watchlist.id)
        chat.returned()
        XCTAssertNil(chat.returning)
    }

    /// The month opens its page and no module: back still finds its row.
    func testBackReturnsToTheRowThatOpenedAPage() {
        chat.rows = [.month, .roundUps]
        chat.leaving(row: .month)
        XCTAssertEqual(chat.returning, HomeChat.Row.month.id)
        chat.returned()
        XCTAssertNil(chat.returning)
    }
}
