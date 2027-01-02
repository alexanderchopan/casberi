import Foundation
import Testing
@testable import Casberi

/// What Add remembers having added. A build that drops a kind still reads what
/// an older one kept: that line goes and every other stays.
struct HomeAddPastTests {
    @Test func aKindNoLongerAddedLeavesTheRest() throws {
        let kept = HomeAddPast(asked: "Watch a token", ended: "Watching SOL", face: .token("SOL"), page: nil)
        let encoded = try JSONEncoder().encode([kept])
        var rows = try #require(try JSONSerialization.jsonObject(with: encoded) as? [[String: Any]])
        // As the build before wrote a subscription: a face and a page of its own.
        var old = rows[0]
        old["id"] = UUID().uuidString
        old["face"] = ["plan": ["_0": "Netflix"]]
        old["page"] = ["plans": [String: Any]()]
        rows.insert(old, at: 0)
        let data = try JSONSerialization.data(withJSONObject: rows)
        #expect(HomeAddPastRules.decode(data) == [kept])
    }
}
