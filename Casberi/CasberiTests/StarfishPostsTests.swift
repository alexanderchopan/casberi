import XCTest
@testable import Casberi

/// A Starfish send whose answer was lost: its row, once the leader says.
@MainActor
final class StarfishPostsTests: XCTestCase {
    private let payload = "0x" + String(repeating: "7e", count: 200)
    private let row = "local:posts-test"
    private var number: String { StarfishPosts.name(payload)! }

    override func setUp() async throws {
        StarfishPosts.leaving(payload)
        StarfishSpends.keep(payload, id: row)
        TacitStarfish.shared.add(.init(id: row, kind: .takeOut, symbol: "DAI", amount: 1.5, at: .now, fee: 0.5, silent: true))
    }

    override func tearDown() async throws {
        for id in [row, number] { TacitStarfish.shared.drop(id) }
        StarfishPosts.forget(number)
    }

    private func move(_ id: String) -> TacitStarfish.Move? { TacitStarfish.shared.moves.first { $0.id == id } }

    func testUnknownHoldsTheNext() async {
        await TacitStarfish.shared.askAfterPosts { _ in .unknown }
        XCTAssertEqual(StarfishPosts.posts.map(\.name), [number])
        let m = move(row)
        XCTAssertNotNil(m)
        XCTAssertEqual(m.map(TacitStarfish.shared.canForce), false, "asked after before it is offered through Ethereum")
    }

    func testTakenGoesOnUnderTheLeadersNumber() async {
        await TacitStarfish.shared.askAfterPosts { _ in .taken }
        XCTAssertTrue(StarfishPosts.posts.isEmpty)
        XCTAssertNil(move(row), "two rows for one send")
        XCTAssertEqual(move(number)?.amount, 1.5)
        XCTAssertNil(move(number)?.silent)
        XCTAssertEqual(StarfishSpends.read(number), payload, "its proof did not follow it")
    }

    func testRefusedGoesAndFreesTheNext() async throws {
        await TacitStarfish.shared.askAfterPosts { _ in .refused }
        XCTAssertNil(move(row))
        try await TacitStarfish.shared.clearToSend()
    }
}
