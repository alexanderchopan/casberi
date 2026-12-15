import Foundation
import Testing
@testable import Casberi

/// A move into Aztec written down before it is sent is found again on
/// Ethereum by its secret's hash (2026-12-15).
@MainActor
struct AztecUnderwayTests {
    private let hash = "102106e9635c" + String(repeating: "0", count: 52)
    private func move(_ symbol: String?, at: Date = .now, readTo: UInt64? = nil) -> AztecUnderway {
        .init(nonce: 7, secretHash: "0x" + hash.uppercased(), symbol: symbol, units: "1", at: at, readTo: readTo)
    }
    private func word(_ s: String) -> String { String(repeating: "0", count: 64 - s.count) + s }
    private func log(_ address: String, _ topic: String, _ words: [String]) -> [String: Any] {
        ["address": address, "topics": [topic], "data": "0x" + words.joined(), "transactionHash": "0xabc"]
    }

    /// The shapes are the portals' own, read from real deposits: Shield's
    /// hash is its third word, gas's the second.
    @Test func findsItsOwnDepositAndNoOther() throws {
        let shield = move("USDC"), gas = move(nil)
        let usdc = try #require(ShieldBridge.assets.first { $0.symbol == "USDC" }).portal
        let other = log(usdc, ShieldBridge.depositTopic, [word("1"), word("0"), word("ff"), word("a"), word("2")])
        let mine = log(usdc.uppercased().replacingOccurrences(of: "0X", with: "0x"), ShieldBridge.depositTopic,
                       [word("1"), word("0"), hash, word("a"), word("2")])
        #expect(shield.mine(in: [other]) == nil)
        #expect(ShieldBridge.message(in: ["logs": [try #require(shield.mine(in: [other, mine]))]], portal: usdc)?.index == "2")
        let top = log(AztecGas.portal, AztecGas.depositTopic, [word("1"), hash, word("b"), word("3")])
        #expect(AztecGas.message(in: ["logs": [try #require(gas.mine(in: [mine, top]))]])?.index == "3")
        #expect(gas.mine(in: [mine]) == nil, "Shield's event is not gas")
        #expect(shield.mine(in: [log(usdc, AztecGas.depositTopic, [hash])]) == nil, "another event of the portal")
    }

    @Test func readsFromBeforeItWasSentAndNeverTwice() {
        let now = Date()
        let hourOld = move("USDC", at: now.addingTimeInterval(-3600))
        #expect(hourOld.firstBlock(head: 1_000_000, now: now) == 1_000_000 - 300 - 50)
        #expect(move("USDC", at: now.addingTimeInterval(-3600), readTo: 999_900).firstBlock(head: 1_000_000, now: now) == 999_901)
        #expect(move("USDC", at: now.addingTimeInterval(3600)).firstBlock(head: 10, now: now) == 0, "a clock ahead, a chain's first blocks")
    }

    /// A reading saved before this existed still opens.
    @Test func anOldReadingStillDecodes() throws {
        let old = try JSONDecoder().decode(AztecAccountStore.Snapshot.self, from: Data(#"{"used":true,"holdings":[]}"#.utf8))
        #expect(old.used && old.underway == nil)
    }
}
