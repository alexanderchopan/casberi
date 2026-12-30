import SwiftUI

/// **FEES, A LINE A NETWORK (user, 2026-12-07: "ethereum should be bigger
/// and we should see two lines").** The window's fees as they added up, day
/// by day, each network its own line from zero, the largest in the primary
/// ink and each smaller one a step quieter, each ending in its network's
/// mark. Stacked bands hid a network of a cent under one too thin to see,
/// and its mark at the top edge named the band under it. The rows under
/// the chart say the figures.
struct FeesLinesChart: View {
    let bands: [Spending.FeeBand]

    static let height: CGFloat = 104
    /// Networks past this fold into the last one drawn.
    static let most = 4
    private static let markSize: CGFloat = 18
    private static let inks: [Double] = [1, 0.55, 0.38, 0.26]
    private static let stroke: CGFloat = 3

    var body: some View {
        let drawn = Self.folded(bands)
        let peak = max(drawn.compactMap { $0.running.last }.max() ?? 0, 0.000_001)
        GeometryReader { geo in
            let gutter = Self.markSize + DS.Space.s2
            let width = max(1, geo.size.width - gutter)
            // The stroke's half stays inside the box at the floor and the top.
            let inset = Self.stroke / 2
            let height = max(1, geo.size.height - Self.stroke)
            let ends = Self.markCentres(drawn.map { inset + height * (1 - CGFloat(($0.running.last ?? 0) / peak)) },
                                        in: geo.size.height)
            ZStack(alignment: .topLeading) {
                // The largest drawn last, on top.
                ForEach(Array(drawn.enumerated()).reversed(), id: \.element.network) { i, band in
                    Self.line(band.running, peak: peak, width: width, height: height)
                        .offsetBy(dx: 0, dy: inset)
                        .stroke(DS.textPrimary.opacity(Self.inks[min(i, Self.inks.count - 1)]),
                                style: StrokeStyle(lineWidth: Self.stroke, lineCap: .round, lineJoin: .round))
                        // A wire a network, lying on the card.
                        .wireShade()
                }
                ForEach(Array(drawn.enumerated()), id: \.element.network) { i, band in
                    FeedScreen.feeNetworkMark(band.network, size: Self.markSize)
                        .offset(x: width + DS.Space.s2, y: ends[i] - Self.markSize / 2)
                }
            }
        }
    }

    /// Where each mark stands at the chart's end: its line's last height,
    /// pushed apart so no two overlap, kept inside the box.
    static func markCentres(_ wanted: [CGFloat], in height: CGFloat) -> [CGFloat] {
        let half = markSize / 2, gap = markSize + 2
        var centres = wanted.map { min(max($0, half), height - half) }
        // From the floor up, each at least a mark above the one under it.
        let order = centres.indices.sorted { centres[$0] > centres[$1] }
        for k in order.indices.dropFirst() {
            let i = order[k], under = centres[order[k - 1]]
            if under - centres[i] < gap { centres[i] = under - gap }
        }
        // Pushed past the top: the whole column slides down to fit.
        if let top = centres.min(), top < half {
            centres = centres.map { $0 + (half - top) }
        }
        return centres
    }

    /// One network's running line, a monotone curve so a day with no sends
    /// is flat, never a dip.
    static func line(_ values: [Double], peak: Double, width: CGFloat, height: CGFloat) -> Path {
        let last = max(1, values.count - 1)
        let points = values.enumerated().map { i, value in
            CGPoint(x: width * CGFloat(i) / CGFloat(last), y: height * (1 - CGFloat(value / peak)))
        }
        var path = Path()
        guard points.count > 1 else { return path }
        path.move(to: points[0])
        curve(&path, through: points)
        return path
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
