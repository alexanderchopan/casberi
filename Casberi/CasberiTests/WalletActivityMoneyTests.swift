import Foundation
import Testing
@testable import Casberi

/// **Activity's money: the box, the day nets and the bank pairs** (prd §2039).
///
/// Each wrong answer here draws a plausible figure: income that was your own
/// transfer, a day net that counts a swap, a card charge and its refund
/// folded into one move.
struct WalletActivityMoneyTests {

    private static let now = Date(timeIntervalSince1970: 1_796_000_000)

    private static func entry(_ usd: Double?, received: Bool?, stayed: Bool = false,
                              days: Double = 0) -> WalletActivityMoney.Entry {
        .init(at: now.addingTimeInterval(-days * 86_400), usd: usd, received: received, stayed: stayed)
    }

    private static func bank(_ sent: Bool, account: String, amount: String = "$1,960.00",
                             shop: Bool = false, hours: Double = 0) -> WalletOwnMoves.Leg {
        .init(id: UUID(), sent: sent, address: nil, counterparty: nil, amount: amount, link: nil,
              at: now.addingTimeInterval(hours * 3600), account: account, shop: shop)
    }

    // MARK: - The money a row adds

    @Test func outIsNegativeAndInPositive() {
        #expect(WalletActivityMoney.signed(Self.entry(12.5, received: false)) == -12.5)
        #expect(WalletActivityMoney.signed(Self.entry(40, received: true)) == 40)
    }

    /// A move between your own places, an unpriced token and a row that is
    /// not a transfer add nothing.
    @Test func whatStayedYoursOrHasNoPriceAddsNothing() {
        #expect(WalletActivityMoney.signed(Self.entry(500, received: false, stayed: true)) == nil)
        #expect(WalletActivityMoney.signed(Self.entry(nil, received: true)) == nil)
        #expect(WalletActivityMoney.signed(Self.entry(9, received: nil)) == nil)
        #expect(WalletActivityMoney.signed(Self.entry(.nan, received: true)) == nil)
    }

    @Test func theFlowSumsBothWays() {
        let flow = WalletActivityMoney.flow([
            Self.entry(10, received: false), Self.entry(2.5, received: false),
            Self.entry(100, received: true), Self.entry(1_000, received: false, stayed: true),
        ])
        #expect(flow.outUSD == 12.5)
        #expect(flow.inUSD == 100)
        #expect(flow.priced == 3)
        #expect(flow.net == 87.5)
    }

    /// Money with no price is counted, so its day can say what it left out;
    /// what stayed yours and what is not a transfer are not.
    @Test func moneyWithNoPriceIsCounted() {
        let entries = [
            Self.entry(10, received: false), Self.entry(nil, received: true),
            Self.entry(0, received: false), Self.entry(nil, received: true, stayed: true),
            Self.entry(nil, received: nil),
        ]
        #expect(WalletActivityMoney.flow(entries).unpriced == 2)
        #expect(WalletActivityMoney.dayUnpriced(entries) == 2)
        #expect(WalletActivityMoney.dayUnpriced([Self.entry(10, received: false)]) == 0)
    }

    /// A day of only your own moves, or of moves that cancel, has no net.
    @Test func aDayThatNetsToNothingSaysNothing() {
        #expect(WalletActivityMoney.dayNet([Self.entry(50, received: false, stayed: true)]) == nil)
        #expect(WalletActivityMoney.dayNet([Self.entry(20, received: false), Self.entry(20, received: true)]) == nil)
        #expect(WalletActivityMoney.dayNet([Self.entry(20, received: false)]) == -20)
    }

    // MARK: - The box

    @Test func theBoxSumsTheWindowAndCountsEveryRow() {
        let reading = WalletActivityFigure.read([
            Self.entry(30, received: false), Self.entry(200, received: true),
            Self.entry(nil, received: nil),
        ], window: .week, now: Self.now)
        #expect(reading.total == 3)
        #expect(reading.flow.outUSD == 30)
        #expect(reading.flow.inUSD == 200)
        #expect(reading.days.reduce(0) { $0 + $1.out } == 30)
    }

    // MARK: - Two of your bank accounts

    @Test func aSumLeavingOneAccountForAnotherPairs() {
        let out = Self.bank(true, account: "Chase · Checking")
        let into = Self.bank(false, account: "Chase · Savings", hours: 20)
        #expect(WalletOwnMoves.pairs([out, into]) == [.init(sent: out.id, received: into.id)])
    }

    @Test func theSameAccountNeverPairsWithItself() {
        let out = Self.bank(true, account: "Chase · Checking")
        let into = Self.bank(false, account: "Chase · Checking")
        #expect(WalletOwnMoves.pairs([out, into]).isEmpty)
    }

    /// A shop's charge on one card and its refund on another are two things.
    @Test func aShopChargeNeverPairs() {
        let out = Self.bank(true, account: "Chase · Sapphire", shop: true)
        let into = Self.bank(false, account: "Chase · Checking")
        #expect(WalletOwnMoves.pairs([out, into]).isEmpty)
    }

    @Test func legsAWeekApartNeverPair() {
        let out = Self.bank(true, account: "Chase · Checking")
        let into = Self.bank(false, account: "Chase · Savings", hours: 24 * 7)
        #expect(WalletOwnMoves.pairs([out, into]).isEmpty)
    }

    @Test func aDifferentSumNeverPairs() {
        let out = Self.bank(true, account: "Chase · Checking")
        let into = Self.bank(false, account: "Chase · Savings", amount: "$1,900.00")
        #expect(WalletOwnMoves.pairs([out, into]).isEmpty)
    }

    // MARK: - The pair's words

    @Test func oneBankLeavesThePairAndTakesTheLine() {
        let both = FeedScreen.walletOwnRoute("Chase · Checking", "Chase · Savings")
        #expect(both.route == "Checking → Savings")
        #expect(both.shared == "Chase")
        let two = FeedScreen.walletOwnRoute("Chase · Checking", "Ally · Savings")
        #expect(two.route == "Chase · Checking → Ally · Savings")
        #expect(two.shared == nil)
    }
}
