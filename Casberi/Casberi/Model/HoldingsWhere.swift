import Foundation
import CoreGraphics

/// **WHERE IT SITS (2026-12-11, user: "it's more like public and private and
/// then where").** Holdings › All ends its tokens with one picture of your
/// own money: Private and Public, each split into the networks it sits on,
/// each block as big as what it holds. Private on Ethereum is Privacy Pools,
/// Railgun and Tacit's Ethereum pool; on Robinhood, Tacit's pool there;
/// Aztec is its own network; Tacit is what the Tacit chain holds (TAC, its
/// farms, its DeFi pool). Public is Home's networks, dollar for dollar.
///
/// What apps hold for you (Linked) is left out: it mixes money off any
/// network with money on these, so a block for it would say nothing about
/// where. The list above names every token; the picture names places only.
///
/// Foundation only: `holdings-where-selftest.sh` compiles it whole.
enum HoldingsWhere {
    struct Block: Equatable, Identifiable {
        let name: String
        let usd: Double
        var id: String { name }
    }

    /// Under this a piece draws nothing: a block of cents is a sliver no
    /// finger can find and no eye can read.
    static let floorUSD: Double = 1

    /// Pieces by network name → one block per network, biggest first, ties
    /// by name; a network under `floorUSD` once merged is left out.
    static func blocks(_ pieces: [(name: String, usd: Double)]) -> [Block] {
        var by: [String: Double] = [:]
        var order: [String] = []
        for piece in pieces where piece.usd.isFinite && piece.usd > 0 && !piece.name.isEmpty {
            if by[piece.name] == nil { order.append(piece.name) }
            by[piece.name, default: 0] += piece.usd
        }
        return order.compactMap { name in
            guard let usd = by[name], usd >= floorUSD else { return nil }
            return Block(name: name, usd: usd)
        }
        .sorted { $0.usd != $1.usd ? $0.usd > $1.usd : $0.name < $1.name }
    }

    /// Tacit's money by where it sits: each network's private ETH on that
    /// network, and the rest of what Tacit counts (TAC, farms, the DeFi
    /// pool) as "Tacit". Nothing while Tacit counts nothing, and never more
    /// than it counts: the picture adds up to Home's Tacit line.
    static func tacit(perNetwork: [(name: String, usd: Double?)], counted: Double?,
                      chainName: String = "Tacit") -> [(name: String, usd: Double)] {
        guard let counted, counted > 0 else { return [] }
        var out: [(name: String, usd: Double)] = []
        var placed = 0.0
        for net in perNetwork {
            guard let usd = net.usd, usd > 0, placed + usd <= counted + 0.005 else { continue }
            out.append((net.name, usd))
            placed += usd
        }
        let rest = counted - placed
        if rest >= 0.005 { out.append((chainName, rest)) }
        return out
    }

    /// The picture stands only when it can say something: money on at least
    /// two blocks between the sides.
    static func shows(private priv: [Block], public pub: [Block]) -> Bool {
        priv.count + pub.count >= 2
    }

    /// Each side's height out of `total`, by its share of the money, neither
    /// under `floor` (a side too short to label is a stripe). One side alone
    /// takes `single`.
    static func heights(private priv: Double, public pub: Double,
                        total: Double, floor: Double, single: Double) -> (private: Double, public: Double) {
        let p = max(0, priv), q = max(0, pub)
        if p <= 0 && q <= 0 { return (0, 0) }
        if p <= 0 { return (0, single) }
        if q <= 0 { return (single, 0) }
        let raw = total * p / (p + q)
        let first = min(max(raw, floor), total - floor)
        return (first, total - first)
    }

    /// **EVERY BLOCK CARRIES ITS NAME (user, 2026-12-11: "why not change
    /// the shapes").** A squarified map gave Ethereum's 84% the side and the
    /// rest slivers no words fit in. Here the biggest network stands on the
    /// left, its width its share held between `leadMin` and `leadMax` of the
    /// side; the rest stack on the right, each as tall as its share of what
    /// is left but never under `row`, one line of words. A small block gives
    /// up exact area for its name; its dollars stay exact.
    static let leadMin = 0.4, leadMax = 0.62

    /// The least height a side needs so every block on the right has `row`.
    static func minHeight(count: Int, row: Double, gap: Double) -> Double {
        count <= 1 ? row : Double(count - 1) * row + Double(count - 2) * gap
    }

    /// Rects for `usds` (biggest first) in `width` × `height`.
    static func layout(_ usds: [Double], width: Double, height: Double,
                       gap: Double, row: Double) -> [CGRect] {
        guard !usds.isEmpty, width > 0, height > 0 else { return [] }
        if usds.count == 1 { return [CGRect(x: 0, y: 0, width: width, height: height)] }
        let total = usds.reduce(0, +)
        let share = total > 0 ? usds[0] / total : 1
        let leadW = (width - gap) * min(max(share, leadMin), leadMax)
        var out = [CGRect(x: 0, y: 0, width: leadW, height: height)]
        let rest = Array(usds.dropFirst())
        let x = leadW + gap, w = width - x
        let free = height - gap * Double(rest.count - 1)
        // Each its share, then the short ones raised to `row` and the others
        // shrunk to pay for it, so the column still fills the side.
        var hs = rest.map { free * $0 / max(rest.reduce(0, +), .ulpOfOne) }
        for _ in 0..<rest.count {
            let low = hs.indices.filter { hs[$0] < row }
            guard !low.isEmpty else { break }
            let need = low.reduce(0) { $0 + (row - hs[$1]) }
            for i in low { hs[i] = row }
            let tall = hs.indices.filter { !low.contains($0) && hs[$0] > row }
            let pool = tall.reduce(0) { $0 + (hs[$1] - row) }
            guard pool > 0 else { break }
            for i in tall { hs[i] -= need * (hs[i] - row) / pool }
        }
        var y = 0.0
        for h in hs {
            out.append(CGRect(x: x, y: y, width: w, height: h))
            y += h + gap
        }
        return out
    }

    /// A block's share of its side, as a whole percent for the reader.
    static func percent(_ usd: Double, of side: Double) -> Int {
        guard side > 0, usd.isFinite else { return 0 }
        return Int((100 * usd / side).rounded())
    }
}
