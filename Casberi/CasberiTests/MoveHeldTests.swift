import Foundation
import Testing
@testable import Casberi

/// **What Send and Swap offer when a node answers for some tokens only.**
///
/// A wrong answer looks like $100 of USDC in Holdings and no Ethereum in
/// Swap (user, 2026-12-15).
struct MoveHeldTests {
    private let usdc = YourAccountOp.dollar(on: YourAccountOp.ethereum)
    private let eth = YourAccountOp.eth

    @Test func aTokenNoNodeAnsweredForStandsOnItsLastReading() {
        let last = [YourAccountTokens.Held(token: usdc, units: "100000000", price: 1)]
        let out = YourAccountTokens.standIns([usdc], wallet: [], last: last)
        #expect(out == last)
    }

    @Test func elseOnTheWalletsReading() throws {
        let out = YourAccountTokens.standIns(
            [usdc, eth],
            wallet: [("USDC", usdc.contract?.lowercased(), 100, 100), ("ETH", nil, 30, 0.01)], last: [])
        #expect(out.map(\.id) == [usdc.contract!.lowercased(), "ETH"])
        #expect(out[0].units == "100000000")
        #expect(abs(try #require(out[1].usd) - 30) < 0.01)
    }

    @Test func aTokenNeitherKnowsIsLeftOut() {
        #expect(YourAccountTokens.standIns([usdc], wallet: [("USDC", "0xdead", 5, 5)], last: []).isEmpty)
    }

    /// The slip names what moves, never "Swap" (user, 2026-12-06).
    @MainActor @Test func theSheetsOwnWordsReachTheSlip() {
        let s = PrivateSendSteps()
        s.begin(.move, plan: .send(.aztec), swap: true)
        let pair = StepSubject(name: "USDC → TAC", networkName: "Ethereum")
        #expect(s.sendAway(from: .move, landed: "Swapped", subject: pair))
        #expect(s.awaySubject == pair)
        s.clearAway()
        #expect(s.awaySubject == nil)
    }

    /// A slow proof ends its wait and the next read skips it: a swap sat on
    /// Checking for 58 seconds (user, 2026-12-15).
    @Test func aSlowProofStopsHoldingTheRead() async {
        let pace = ChainVerifyStore.Pace()
        let began = Date()
        let late = await ChainVerifyStore.withinWait(0.2, pace: pace) { try? await Task.sleep(for: .seconds(30)); return "0x1" }
        #expect(late == nil)
        #expect(Date().timeIntervalSince(began) < 5)
        #expect(pace.slowSince != nil)
        #expect(await ChainVerifyStore.withinWait(5, pace: pace) { "0x1" } == nil, "the next read waited on a proof again")
    }

    @Test func aProofInTimeIsTheAnswer() async {
        let pace = ChainVerifyStore.Pace()
        let v = await ChainVerifyStore.withinWait(5, pace: pace) { "0x1" }
        #expect(v as? String == "0x1")
        #expect(pace.slowSince == nil)
    }
}
