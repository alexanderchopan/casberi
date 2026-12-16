import Foundation
import Testing
@testable import Casberi

/// **The Round-ups heap** (2026-12-07): a pile whose coins overlap or leave
/// the box.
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
}
