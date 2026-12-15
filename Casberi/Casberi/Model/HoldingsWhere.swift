import Foundation
import CoreGraphics

/// **WHERE IT SITS (2026-12-11, user: "it's more like public and private and
/// then where"; 2026-12-15, owner: "that treemap is so large").** Holdings ›
/// All ends its tokens with one picture of your own money: Private beside
/// Public, each side as wide as its share and split into its places, each
/// block's AREA what it holds. Private's are the places its chips name
/// (Tacit, Privacy Pools, Railgun, Aztec), Public's are the networks: Home's
/// own sums, dollar for dollar.
///
/// What apps hold for you (Linked) is left out: it is a door under the
/// picture. The list above names every token; the picture names places only.
///
/// Foundation only: `holdings-where-selftest.sh` compiles it whole.
enum HoldingsWhere {
    struct Block: Equatable, Identifiable {
        let id: String
        let name: String
        let usd: Double
    }

    /// One drawn tile: a place, or the ones too small to stand alone.
    struct Tile: Equatable {
        let blocks: [Block]
        let rect: CGRect
        var usd: Double { blocks.reduce(0) { $0 + $1.usd } }
    }

    /// Under this a piece draws nothing: a block of cents is a sliver no
    /// finger can find and no eye can read.
    static let floorUSD: Double = 1

    /// Places → blocks, biggest first, ties by name; one place once, and one
    /// under `floorUSD` left out.
    static func blocks(_ pieces: [(id: String, name: String, usd: Double)]) -> [Block] {
        var by: [String: (name: String, usd: Double)] = [:]
        for piece in pieces where piece.usd.isFinite && piece.usd > 0 && !piece.name.isEmpty {
            by[piece.id] = (piece.name, (by[piece.id]?.usd ?? 0) + piece.usd)
        }
        return by.filter { $0.value.usd >= floorUSD }
            .map { Block(id: $0.key, name: $0.value.name, usd: $0.value.usd) }
            .sorted { $0.usd != $1.usd ? $0.usd > $1.usd : $0.name < $1.name }
    }

    /// The picture stands only when it can say something: money on at least
    /// two blocks between the sides.
    static func shows(private priv: [Block], public pub: [Block]) -> Bool {
        priv.count + pub.count >= 2
    }

    /// Each side's width out of `total`, by its share of the money, neither
    /// under `floor`, so its name and its largest place can stand in it. One
    /// side alone takes all of it.
    static func widths(private priv: Double, public pub: Double,
                       total: Double, gap: Double, floor: Double) -> (private: Double, public: Double) {
        let p = max(0, priv), q = max(0, pub)
        if p <= 0 && q <= 0 { return (0, 0) }
        if p <= 0 { return (0, total) }
        if q <= 0 { return (total, 0) }
        let room = max(0, total - gap), low = min(floor, room / 2)
        let first = min(max(room * p / (p + q), low), room - low)
        return (first, room - first)
    }

    /// **AREA IS THE MONEY (2026-12-15).** The lead block was held to a
    /// column, so $3,392 stood barely larger than $848. Squarified, every
    /// block is its true share. One too thin for `minSide` joins the next
    /// smallest in one block; a lone small one keeps its name and is raised
    /// to the floor, the one size here that is not exact.
    static func layout(_ blocks: [Block], width: Double, height: Double,
                       gap: Double, minSide: Double) -> [Tile] {
        guard !blocks.isEmpty, width > 0, height > 0 else { return [] }
        var kept = blocks, folded: [Block] = []
        // Where no split clears the floor, the one that came nearest.
        var best: (least: Double, tiles: [Tile]) = (-1, [])
        while true {
            let total = blocks.reduce(0) { $0 + $1.usd }
            var groups = kept.map { (blocks: [$0], usd: $0.usd) }
            if !folded.isEmpty {
                let sum = folded.reduce(0) { $0 + $1.usd }
                // Raised until it clears the floor.
                var drawn = max(sum, total * min(0.5, minSide * minSide * 1.2 / (width * height)))
                var rects: [CGRect] = []
                for _ in 0..<8 {
                    groups = kept.map { ([$0], $0.usd) } + [(folded, drawn)]
                    groups.sort { $0.usd > $1.usd }
                    rects = squarify(groups.map(\.usd), width: width, height: height, gap: gap)
                    let at = groups.firstIndex { $0.blocks == folded } ?? 0
                    if min(rects[at].width, rects[at].height) >= minSide { break }
                    drawn *= 1.3
                }
            }
            let rects = squarify(groups.map(\.usd), width: width, height: height, gap: gap)
            let least = rects.map { min($0.width, $0.height) }.min() ?? 0
            if least > best.least { best = (least, zip(groups, rects).map { Tile(blocks: $0.blocks, rect: $1) }) }
            guard least < minSide, kept.count > 1, let small = kept.popLast() else { return best.tiles }
            folded.insert(small, at: 0)
        }
    }

    /// Squarified rects for `values`, largest first (Bruls, Huizing & van
    /// Wijk), `gap` between them and none along the outer edge.
    static func squarify(_ values: [Double], width: Double, height: Double, gap: Double) -> [CGRect] {
        let sum = values.reduce(0, +)
        guard sum > 0 else { return [] }
        let whole = CGRect(x: 0, y: 0, width: width, height: height)
        var queue = values.map { $0 / sum * width * height }[...]
        var free = whole
        var out: [CGRect] = []
        func worst(_ row: [Double], _ side: Double) -> Double {
            let s = row.reduce(0, +)
            guard s > 0, side > 0, let hi = row.max(), let lo = row.min(), lo > 0 else { return .infinity }
            return max(side * side * hi / (s * s), s * s / (side * side * lo))
        }
        while let first = queue.popFirst() {
            let side = min(free.width, free.height)
            var row = [first]
            while let next = queue.first, worst(row + [next], side) <= worst(row, side) {
                row.append(next)
                queue.removeFirst()
            }
            let area = row.reduce(0, +), thick = area / side
            var offset = 0.0
            let across = free.width >= free.height
            for cell in row {
                let long = cell / thick
                out.append(across ? CGRect(x: free.minX, y: free.minY + offset, width: thick, height: long)
                                  : CGRect(x: free.minX + offset, y: free.minY, width: long, height: thick))
                offset += long
            }
            free = across ? CGRect(x: free.minX + thick, y: free.minY, width: free.width - thick, height: free.height)
                          : CGRect(x: free.minX, y: free.minY + thick, width: free.width, height: free.height - thick)
        }
        return out.map { rect in
            let h = gap / 2
            let x0 = rect.minX > 0.5 ? rect.minX + h : rect.minX, x1 = rect.maxX < width - 0.5 ? rect.maxX - h : rect.maxX
            let y0 = rect.minY > 0.5 ? rect.minY + h : rect.minY, y1 = rect.maxY < height - 0.5 ? rect.maxY - h : rect.maxY
            return CGRect(x: x0, y: y0, width: max(0, x1 - x0), height: max(0, y1 - y0))
        }
    }
}
