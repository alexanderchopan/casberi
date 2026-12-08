import Foundation

/// **THE ROUND-UPS HEAP (user, 2026-12-07: "for roundups i like the heap.
/// it's more fun").** Every send's change as a coin, as big as its cents,
/// dropped into a box and left where it comes to rest.
///
/// Foundation-only and pure, so the pile is the same pile on every draw:
/// `CasberiTests/CoinHeapTests`.
enum CoinHeap {

    struct Coin: Equatable {
        /// Its place in the changes handed in.
        let index: Int
        let x: Double
        let y: Double
        let radius: Double
    }

    /// The most coins a heap draws: the newest, as the ledger keeps them.
    static let most = 48

    /// A coin's radius before the heap is fitted: its area follows its
    /// cents, between a cent and a dollar; Earlier's dollars (the change
    /// from before the list) grow on to four dollars, so it reads as more.
    static func radius(_ change: Double) -> Double {
        let cents = min(4, max(0.01, change.isFinite ? change : 0.01))
        return 9 + 15 * cents.squareRoot()
    }

    /// Where each coin rests in a box `width` by `height`, origin top-left.
    /// Each drops where it lands lowest; the pile shrinks until it fits.
    static func pack(_ changes: [Double], width: Double, height: Double) -> [Coin] {
        guard width > 0, height > 0, !changes.isEmpty else { return [] }
        var scale = 1.0
        for _ in 0..<12 {
            let coins = drop(changes.map { radius($0) * scale }, width: width, height: height)
            if coins.allSatisfy({ $0.y - $0.radius >= 0 }) { return coins }
            scale *= 0.88
        }
        return drop(changes.map { radius($0) * scale }, width: width, height: height)
            .filter { $0.y - $0.radius >= 0 }
    }

    private static func drop(_ radii: [Double], width: Double, height: Double) -> [Coin] {
        var placed: [Coin] = []
        for (index, r) in radii.enumerated() where r * 2 <= width {
            // Where it would like to fall: spread by a fixed sequence, never
            // by chance, so a redraw is the same heap.
            let want = r + (width - 2 * r) * fraction(index)
            var best: (x: Double, y: Double)?
            var x = r
            while x <= width - r {
                var y = height - r
                for coin in placed {
                    let dx = abs(coin.x - x), reach = coin.radius + r
                    guard dx < reach else { continue }
                    y = min(y, coin.y - (reach * reach - dx * dx).squareRoot())
                }
                // Lowest wins; between equals, the one nearer where it fell.
                if best == nil || y > best!.y + 0.5
                    || (abs(y - best!.y) <= 0.5 && abs(x - want) < abs(best!.x - want)) {
                    best = (x, y)
                }
                x += 2
            }
            if let best { placed.append(Coin(index: index, x: best.x, y: best.y, radius: r)) }
        }
        return placed
    }

    /// The golden-ratio sequence: 0..<1, evenly spread, in a fixed order.
    private static func fraction(_ index: Int) -> Double {
        let value = Double(index + 1) * 0.618_033_988_749_895
        return value - value.rounded(.down)
    }
}
