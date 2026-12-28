import XCTest
@testable import Casberi

/// Home's list: one row open at a time, what is asked inside it answered under
/// it, and all of it shut once you come back to the app.
@MainActor
final class HomeChatTests: XCTestCase {
    private let chat = HomeChat.shared
    private let month = HomeChat.thisMonth()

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

    func testWhatIsAskedInsideStandsUnderIt() {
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
        chat.open(.statement(month))
        chat.ask(.fees(month))
        XCTAssertEqual(chat.openRow, .month)
    }

    func testTheRowOpenedTwiceLandsTwice() {
        chat.open(.risks)
        let first = chat.latest
        chat.open(.risks)
        chat.open(.risks)
        XCTAssertNotEqual(chat.latest, first)
        XCTAssertEqual(chat.latest?.target, HomeChat.Row.risks.id)
    }

    /// A row opened stays put; what is asked inside it leads the page.
    func testAnOpenRowStaysWhereItWasTapped() {
        chat.open(.statement(month))
        XCTAssertEqual(chat.latest?.inPlace, true)
        chat.ask(.subscriptions)
        XCTAssertEqual(chat.latest?.inPlace, false)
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

    /// Transactions opens its page and no module: back still finds its row.
    func testBackReturnsToTheRowThatOpenedAPage() {
        chat.rows = [.transactions, .month]
        chat.leaving(row: .transactions)
        XCTAssertEqual(chat.returning, HomeChat.Row.transactions.id)
        chat.returned()
        XCTAssertNil(chat.returning)
    }
}
