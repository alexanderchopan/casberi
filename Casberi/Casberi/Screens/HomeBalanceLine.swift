import SwiftUI

/// **THE BALANCE'S LINE (2026-12-16).** One plain white line under the
/// balance, ending in a dot at now, with what it moved beside no chart of its
/// own: press and drag along it and the balance says what you had that day.
/// It was the Holdings page's; that page is gone.
struct HomeBalanceLine: View {
    let points: [WalletStore.ValueSample]
    @Binding var scrub: Int?
    let touchable: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title3) private var height: CGFloat = 34
    @State private var drawn: CGFloat = Self.drew ? 1 : 0
    /// It draws itself once a launch.
    @MainActor private static var drew = false

    /// The longest window the record can answer, ending on the figure Home
    /// shows now; nothing until two readings exist.
    static func points(_ samples: [WalletStore.ValueSample], now: Double) -> [WalletStore.ValueSample] {
        guard let range = WalletRange.offered(for: samples).last else { return [] }
        let kept = range.clip(samples)
        guard let last = kept.last, abs(last.usd - now) >= 0.5 else { return kept }
        return kept + [.init(at: .now, usd: now)]
    }

    /// "+$3,793 since Dec 13", or "in 30 days" once the record is that old.
    static func words(_ points: [WalletStore.ValueSample]) -> String? {
        guard points.count > 1, let first = points.first, let last = points.last else { return nil }
        let move = last.usd - first.usd
        guard abs(move) >= 0.5 else { return nil }
        let size = WalletValue.exactMoney(abs(move).rounded())
        let signed = (move > 0 ? "+" : "\u{2212}") + size
        let range: WalletRange = last.at.timeIntervalSince(first.at) > WalletRange.week.span + 86_400 ? .month : .week
        if first.at > Date.now.addingTimeInterval(-range.span + 86_400) {
            let day = first.at.formatted(.dateTime.month(.abbreviated).day())
            return String(localized: "\(signed) since \(day)")
        }
        return range == .month ? String(localized: "\(signed) in 30 days") : String(localized: "\(signed) in 7 days")
    }

    /// The line's height with no line in it.
    static var room: some View {
        HomeBalanceLineRoom()
    }

    var body: some View {
        if let chart = TokenChart.from(samples: points) {
            TokenChartPlot(chart: chart, accent: DS.textPrimary, height: height, pulses: false,
                           lineWidth: 2, fillOpacity: 0, endpointDot: true,
                           cursorIndex: scrub,
                           onScrub: touchable ? { at in
                               withAnimation(reduceMotion ? nil : at == nil ? DS.Motion.standard : .snappy(duration: 0.15)) {
                                   scrub = at
                               }
                           } : nil)
                .animation(nil, value: scrub)
                .environment(\.chartTicks, points.map { Int($0.at.timeIntervalSince1970 / 86_400) })
                // The end dot's own radius, or the edge cuts it in half.
                .padding(.trailing, DS.Space.s1)
                .mask(alignment: .leading) {
                    GeometryReader { geo in
                        Rectangle().frame(width: (geo.size.width + DS.Space.s1) * drawn, height: geo.size.height + DS.Space.s4)
                            .offset(y: -DS.Space.s2)
                    }
                }
                .onAppear {
                    guard !Self.drew else { return }
                    Self.drew = true
                    if reduceMotion { drawn = 1 } else { withAnimation(.easeOut(duration: 0.9).delay(0.25)) { drawn = 1 } }
                }
                .accessibilityHidden(true)
        }
    }
}

private struct HomeBalanceLineRoom: View {
    @ScaledMetric(relativeTo: .title3) private var height: CGFloat = 34
    var body: some View { Color.clear.frame(height: height).accessibilityHidden(true) }
}
