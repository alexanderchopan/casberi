import XCTest
@testable import Casberi

/// Home's list: one row open at a time, what is asked inside it answered under
/// it, and nothing left once Home is back over it.
@MainActor
final class HomeChatTests: XCTestCase {
    private let chat = HomeChat.shared
    private let month = HomeChat.thisMonth()

    override func setUp() async throws { await MainActor.run { chat.end() } }
    override func tearDown() async throws { await MainActor.run { chat.end() } }

    func testOneRowIsOpenAtATime() {
        chat.openList()
        chat.open(.watchlist)
        chat.open(.risks)
        XCTAssertEqual(chat.openRow, .risks)
        XCTAssertEqual(chat.trail.count, 1)
        chat.open(.risks)
        XCTAssertNil(chat.openRow, "tapped again, a row shuts itself")
    }

    func testWhatIsAskedInsideStandsUnderIt() {
        chat.openList()
        chat.open(.statement(month))
        chat.ask(.places(month))
        chat.ask(.subscriptions)
        chat.ask(.places(month))
        XCTAssertEqual(chat.trail.map(\.ask), [.statement(month), .subscriptions, .places(month)])
        XCTAssertEqual(chat.openRow, .month)
        chat.ask(.statement(month))
        XCTAssertEqual(chat.trail.map(\.ask), [.statement(month)])
    }

    /// What has no row of its own opens none.
    func testAnAnswerInsideIsNoRow() {
        chat.openList()
        chat.open(.statement(month))
        chat.ask(.fees(month))
        XCTAssertEqual(chat.openRow, .month)
    }

    func testTheRowOpenedTwiceLandsTwice() {
        chat.openList()
        chat.open(.risks)
        let first = chat.latest
        chat.open(.risks)
        chat.open(.risks)
        XCTAssertNotEqual(chat.latest, first)
        XCTAssertEqual(chat.latest?.target, HomeChat.Row.risks.id)
    }

    /// A row opened stays put: Home shows down to the next row, or the plate.
    func testAnOpenRowShowsDownToWhatFollowsIt() {
        chat.openList()
        chat.rows = [.month, .watchlist, .risks]
        chat.open(.statement(month))
        XCTAssertEqual(chat.latest?.after, HomeChat.Row.watchlist.id)
        chat.open(.risks)
        XCTAssertEqual(chat.latest?.after, HomeChat.keptID)
        chat.ask(.subscriptions)
        XCTAssertNil(chat.latest?.after, "what is asked inside leads the page")
    }

    func testClosingKeepsTheRowsUntilHomeIsOverThem() {
        chat.openList()
        chat.open(.risks)
        chat.closeList()
        XCTAssertTrue(chat.listStands)
        chat.cleared()
        XCTAssertFalse(chat.listStands)
        XCTAssertTrue(chat.turns.isEmpty)
        // Opened again before the slide ended: the late clearing leaves it.
        chat.openList()
        chat.closeList()
        chat.openList()
        chat.cleared()
        XCTAssertTrue(chat.listStands)
    }

    func testBackReturnsToTheRowAPageWasOpenedFrom() {
        chat.openList()
        chat.open(.watchlist)
        chat.leaving(.watchlist)
        XCTAssertEqual(chat.returning, HomeChat.Row.watchlist.id)
        chat.returned()
        XCTAssertNil(chat.returning)
    }

    func testTheDaysFigureStandsInItsSentence() {
        let day = HomeDay(money: "$143", said: "You spent $143 today", faces: [])
        XCTAssertEqual(day.before, "You spent ")
        XCTAssertEqual(day.after, " today")
    }
}
