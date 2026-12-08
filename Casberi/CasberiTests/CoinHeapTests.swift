import Foundation
import Testing
@testable import Casberi

/// **The Round-ups heap and Transactions' sizes** (2026-12-07): a pile whose
/// coins overlap or leave the box, and a row sized by a month of two rows.
struct CoinHeapTests {

    @Test func coinsRestInsideTheBoxAndNeverOverlap() {
        let changes = (0..<40).map { Double(($0 * 37) % 99 + 1) / 100 }
        let coins = CoinHeap.pack(changes, width: 340, height: 132)
        #expect(coins.count == changes.count)
        for coin in coins {
            #expect(coin.x - coin.radius >= -0.001 && coin.x + coin.radius <= 340.001)
            #expect(coin.y - coin.radius >= -0.001 && coin.y + coin.radius <= 132.001)
        }
        for (i, a) in coins.enumerated() {
            for b in coins[(i + 1)...] {
                let apart = ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
                #expect(apart >= a.radius + b.radius - 0.01)
            }
        }
    }

    @Test func aBiggerChangeIsABiggerCoinAndTheHeapIsTheSameTwice() {
        #expect(CoinHeap.radius(0.9) > CoinHeap.radius(0.1))
        let changes = [0.9, 0.12, 0.5, 0.33]
        #expect(CoinHeap.pack(changes, width: 300, height: 120) == CoinHeap.pack(changes, width: 300, height: 120))
        #expect(CoinHeap.pack([], width: 300, height: 120).isEmpty)
    }

    private static let now = Date(timeIntervalSince1970: 1_796_000_000)

    private static func entry(_ usd: Double?, received: Bool? = false, stayed: Bool = false) -> WalletActivityMoney.Entry {
        .init(at: now, usd: usd, received: received, stayed: stayed)
    }

    @Test func aRowIsSizedByItsShareOfTheMonthsMoney() {
        let entries: [Int: WalletActivityMoney.Entry] = [
            0: Self.entry(500, received: true), 1: Self.entry(300), 2: Self.entry(100),
            3: Self.entry(60), 4: Self.entry(40),
            5: Self.entry(900, stayed: true), 6: Self.entry(nil), 7: Self.entry(80, received: nil),
        ]
        let shares = WalletActivityMoney.monthShares(entries)
        #expect(shares[0] == 0.5)
        #expect(shares[4] == 0.04)
        // What stayed yours, has no price or is no transfer is never sized.
        #expect(shares[5] == nil && shares[6] == nil && shares[7] == nil)
    }

    @Test func theOldestMonthHeldSizesNothingBesideALaterOne() {
        var entries: [Int: WalletActivityMoney.Entry] = [:]
        for i in 0..<5 { entries[i] = Self.entry(100) }
        for i in 5..<10 {
            entries[i] = .init(at: Self.now.addingTimeInterval(-40 * 86_400), usd: 100, received: false, stayed: false)
        }
        let shares = WalletActivityMoney.monthShares(entries)
        #expect(shares.count == 5 && shares[0] == 0.2 && shares[7] == nil)
    }

    @Test func aMonthOfAFewRowsSizesNothing() {
        let entries = [0: Self.entry(500), 1: Self.entry(5), 2: Self.entry(5)]
        #expect(WalletActivityMoney.monthShares(entries).isEmpty)
    }
}
