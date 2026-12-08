import SwiftUI

/// **FEES, STACKED BY NETWORK (user, 2026-12-07: "for fees, i like the
/// stacked").** The window's fees as they added up, day by day, a band a
/// network, the largest at the foot in the primary ink and each one above
/// it a step quieter. Each band ends in its network's mark; the rows under
/// the chart say the figures.
struct FeesStackedChart: View {
    let bands: [Spending.FeeBand]

    static let height: CGFloat = 104
    /// Bands past this fold into the last one drawn.
    static let most = 4
    private static let markSize: CGFloat = 18
    private static let inks: [Double] = [1, 0.55, 0.32, 0.18]

    var body: some View {
        let drawn = Self.folded(bands)
        let tops = Self.tops(drawn)
        let peak = max(tops.last?.last ?? 0, 0.000_001)
        GeometryReader { geo in
            let gutter = Self.markSize + DS.Space.s2
            let width = max(1, geo.size.width - gutter)
            let height = geo.size.height
            let floor = [Double](repeating: 0, count: tops.first?.count ?? 0)
            ZStack(alignment: .topLeading) {
                ForEach(Array(drawn.enumerated()), id: \.element.network) { i, _ in
                    Self.band(top: tops[i], bottom: i == 0 ? floor : tops[i - 1],
                              peak: peak, width: width, height: height)
                        .fill(DS.textPrimary.opacity(Self.inks[min(i, Self.inks.count - 1)]))
                }
                let ends = Self.markCentres(tops, peak: peak, height: height)
                ForEach(Array(drawn.enumerated()), id: \.element.network) { i, band in
                    FeedScreen.feeNetworkMark(band.network, size: Self.markSize)
                        .offset(x: width + DS.Space.s2, y: ends[i] - Self.markSize / 2)
                }
            }
        }
    }

    /// At most `most` bands: the largest, and the rest as one.
    static func folded(_ bands: [Spending.FeeBand]) -> [Spending.FeeBand] {
        let live = bands.filter { ($0.running.last ?? 0) > 0 }
        guard live.count > most else { return live }
        var rest = [Double](repeating: 0, count: live[0].running.count)
        for band in live[(most - 1)...] {
            for (i, value) in band.running.enumerated() where i < rest.count { rest[i] += value }
        }
        return Array(live[..<(most - 1)]) + [Spending.FeeBand(network: String(localized: "Other"), running: rest)]
    }

    /// Each band's upper edge: its own running sum on those under it.
    static func tops(_ bands: [Spending.FeeBand]) -> [[Double]] {
        var out: [[Double]] = []
        for band in bands {
            let under = out.last
            out.append(band.running.enumerated().map { i, value in value + (under.map { i < $0.count ? $0[i] : 0 } ?? 0) })
        }
        return out
    }

    /// Where each band's mark stands at the chart's end: its band's middle,
    /// pushed apart so no two overlap, kept inside the chart.
    static func markCentres(_ tops: [[Double]], peak: Double, height: CGFloat) -> [CGFloat] {
        var centres: [CGFloat] = []
        var under = 0.0
        for top in tops {
            let end = top.last ?? 0
            centres.append(height * (1 - CGFloat((under + end) / 2 / peak)))
            under = end
        }
        let gap = markSize + 2
        // From the foot up: each mark at least a mark above the one under it.
        for i in centres.indices.dropFirst() where centres[i - 1] - centres[i] < gap {
            centres[i] = centres[i - 1] - gap
        }
        if let first = centres.first, first > height - markSize / 2 {
            let lift = first - (height - markSize / 2)
            centres = centres.map { $0 - lift }
        }
        return centres
    }

    /// The closed shape between two running lines, both drawn as monotone
    /// curves so a day with no sends is flat, never a dip.
    static func band(top: [Double], bottom: [Double], peak: Double, width: CGFloat, height: CGFloat) -> Path {
        func points(_ values: [Double]) -> [CGPoint] {
            let last = max(1, values.count - 1)
            return values.enumerated().map { i, value in
                CGPoint(x: width * CGFloat(i) / CGFloat(last), y: height * (1 - CGFloat(value / peak)))
            }
        }
        let upper = points(top), lower = points(bottom)
        var path = Path()
        guard upper.count > 1, lower.count == upper.count else { return path }
        path.move(to: upper[0])
        curve(&path, through: upper)
        path.addLine(to: lower[lower.count - 1])
        curve(&path, through: lower.reversed())
        path.closeSubpath()
        return path
    }

    /// A monotone cubic through `points` (Fritsch–Carlson tangents), from
    /// the path's current point, which is `points[0]`.
    private static func curve(_ path: inout Path, through points: [CGPoint]) {
        let n = points.count
        guard n > 1 else { return }
        var slopes = [CGFloat](repeating: 0, count: n - 1)
        for i in 0..<(n - 1) {
            let dx = points[i + 1].x - points[i].x
            slopes[i] = dx == 0 ? 0 : (points[i + 1].y - points[i].y) / dx
        }
        var tangents = [CGFloat](repeating: 0, count: n)
        tangents[0] = slopes[0]
        tangents[n - 1] = slopes[n - 2]
        for i in 1..<(n - 1) where n > 2 {
            tangents[i] = slopes[i - 1] * slopes[i] <= 0 ? 0 : (slopes[i - 1] + slopes[i]) / 2
        }
        for i in 0..<(n - 1) {
            guard slopes[i] != 0 else { tangents[i] = 0; tangents[i + 1] = 0; continue }
            let a = tangents[i] / slopes[i], b = tangents[i + 1] / slopes[i]
            let reach = a * a + b * b
            if reach > 9 {
                let t = 3 / reach.squareRoot()
                tangents[i] = t * a * slopes[i]
                tangents[i + 1] = t * b * slopes[i]
            }
        }
        for i in 0..<(n - 1) {
            let dx = (points[i + 1].x - points[i].x) / 3
            path.addCurve(to: points[i + 1],
                          control1: CGPoint(x: points[i].x + dx, y: points[i].y + tangents[i] * dx),
                          control2: CGPoint(x: points[i + 1].x - dx, y: points[i + 1].y - tangents[i + 1] * dx))
        }
    }
}
