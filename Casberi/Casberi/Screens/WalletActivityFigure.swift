import SwiftUI

/// **ACTIVITY'S BOX: WHAT WENT OUT AND WHAT CAME IN (prd §2039, retiring
/// §1480 item 3's count).** "27 transactions this month" said how busy the
/// money was, never how much moved, over a month of empty bars on the 2nd.
/// The box leads with the window's money out and in, the line says it
/// against the last window to the same point and keeps the count.
///
/// **THE HEAD IS ON THE PAGE (owner, 2026-12-11; it was a straight slip from
/// 2026-12-07).** In and Out side by side, then the line that draws them:
/// money out so far, day by day, over the last window's, then Yours ·
/// Everything and Week · Month as slim words (§942, §1468). The slip stays
/// where its lines add up: Statement and a move's receipt.
///
/// It sums `WalletActivityMoney`'s entries, the same the day headers add, so
/// the box, the days and the rows can never disagree. A move that stayed
/// yours adds nothing; a token with no price is counted, never priced.
struct WalletActivityFigure: View {
    let entries: [WalletActivityMoney.Entry]
    @AppStorage("wallet.activity.window") private var windowRaw = Spending.Window.month.rawValue

    private var window: Spending.Window { Spending.Window(rawValue: windowRaw) ?? .month }

    /// The window's days, each with its count and its dollars out, and the totals.
    struct Reading: Equatable {
        var days: [(day: Date, count: Int, out: Double, ahead: Bool)]
        var total: Int
        var flow: WalletActivityMoney.Flow
        /// The last window's money out to the same point; nil while the
        /// record does not reach that far back.
        var earlierOut: Double?
        /// The last window's money out, day by day, its whole length; empty
        /// while the record does not reach that far back.
        var earlierDays: [Double] = []

        static func == (a: Reading, b: Reading) -> Bool {
            a.total == b.total && a.flow == b.flow && a.earlierOut == b.earlierOut && a.days.count == b.days.count
                && a.earlierDays == b.earlierDays
        }
    }

    /// Pure: what the box draws for `entries` in `window` at `now`.
    static func read(_ entries: [WalletActivityMoney.Entry], window: Spending.Window, now: Date = .now,
                     calendar: Calendar = .current) -> Reading {
        // Through the end of today: the list shows every row dated today,
        // and a bank dates a day's charges at a fixed hour, so a cut at the
        // clock said "0 this month" over rows listed under Today.
        let now = Spending.endOfDay(now, calendar)
        let unit: Calendar.Component = window == .week ? .weekOfYear : .month
        guard let span = calendar.dateInterval(of: unit, for: now) else {
            return Reading(days: [], total: 0, flow: .init(), earlierOut: nil)
        }
        let inside = entries.filter { span.contains($0.at) && $0.at <= now }
        var counts: [Date: Int] = [:]
        var outs: [Date: Double] = [:]
        for e in inside {
            let day = calendar.startOfDay(for: e.at)
            counts[day, default: 0] += 1
            if let s = WalletActivityMoney.signed(e), s < 0 { outs[day, default: 0] -= s }
        }
        var days: [(Date, Int, Double, Bool)] = []
        var day = span.start
        while day < span.end {
            days.append((day, counts[day] ?? 0, outs[day] ?? 0, day > now))
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        // The last window to the same point: as far into it as now is into this.
        let into = now.timeIntervalSince(span.start)
        var earlierOut: Double?
        var earlierDays: [Double] = []
        if let last = calendar.date(byAdding: unit, value: -1, to: span.start) {
            let cut = last.addingTimeInterval(into)
            // Only once the record reaches that far back: a young record has
            // nothing to compare, and "$0 last month" would be a false fact.
            if let oldest = entries.map(\.at).min(), oldest <= last {
                earlierOut = WalletActivityMoney.flow(entries.filter { $0.at >= last && $0.at <= cut }).outUSD
                var outs: [Date: Double] = [:]
                for e in entries where e.at >= last && e.at < span.start {
                    if let s = WalletActivityMoney.signed(e), s < 0 { outs[calendar.startOfDay(for: e.at), default: 0] -= s }
                }
                var day = last
                while day < span.start {
                    earlierDays.append(outs[day] ?? 0)
                    guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                    day = next
                }
            }
        }
        return Reading(days: days, total: inside.count, flow: WalletActivityMoney.flow(inside),
                       earlierOut: earlierOut, earlierDays: earlierDays)
    }

    var body: some View {
        let reading = Self.read(entries, window: window)
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        // In, then Out, as a statement reads (user, 2026-12-07: "shouldn't in
        // come before out?"); the comparison stays under them, Out's. Whole
        // dollars: the head is a size, and the rows under it keep the cents.
        // **THE HEAD IS OFF THE PAPER (owner, 2026-12-11, retiring
        // 2026-12-07's slip and 2026-12-10's "the line is on the slip"):**
        // paper is a document whose lines add up (Statement, a move's
        // receipt); two figures and a pace line add up to nothing. Fees,
        // Places, Round-ups and Watchlist draw their chart on the page, and
        // with nothing on paper the head is one bare block, never a second
        // object loose beside a slip. One bubble since 2026-12-15, the
        // figures and the line in it, its windows under it (`DSOpening`).
        VStack(alignment: .leading, spacing: DSBubble.gap) {
        DSOpening(wide: true) {
            // **THE TWO ARE ONE SIZE (2026-12-15).** Each shrank on its own,
            // so a long In stood smaller than a short Out beside it. The pair
            // steps down together, then stacks; neither is ever cut.
            ViewThatFits(in: .horizontal) {
                flowPair(reading, mask: mask, style: .price40)
                flowPair(reading, mask: mask, style: .price28)
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    flowIn(reading, mask: mask, style: .price28)
                    flowOut(reading, mask: mask, style: .price28)
                }
            }
            // Drawn only once there is a last window to draw against (§83).
            if reading.earlierOut != nil, let pace = Self.pace(reading), mask == nil {
                // **THE CHART IS THE COMPARISON (owner, 2026-12-16):** the line
                // of words over it said it twice. VoiceOver hears the words.
                WalletPaceLines(now: pace.now, before: pace.before,
                                beforeName: window == .week ? String(localized: "Last week")
                                    : FeedScreen.spendingLastWindow(.month))
                    .frame(height: WalletPaceLines.height)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: compareLine(reading)))
            }
        }
            // **WEEK AND MONTH ARE THE BAR (owner, 2026-12-22, over D8's
            // words at the left edge):** the card's width, as Home's lens is.
            // The whose switch that led this foot offers nothing (prd §1969).
            DSRangeChips(ranges: Spending.Window.allCases, range: window,
                         label: { $0 == .week ? String(localized: "Week") : String(localized: "Month") },
                         bubbles: true) { picked in
                windowRaw = picked.rawValue
            }
        }
        .dsOpeningEdge()
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    /// Money out so far, running, against the last window's whole run: each
    /// a share of the taller of the two. Nil while there is no last window,
    /// or nothing went out in either.
    static func pace(_ reading: Reading) -> (now: [Double], before: [Double])? {
        guard !reading.earlierDays.isEmpty else { return nil }
        func running(_ days: [Double]) -> [Double] {
            var sum = 0.0
            return days.map { sum += $0; return sum }
        }
        let now = running(reading.days.filter { !$0.ahead }.map(\.out))
        let before = running(reading.earlierDays)
        let top = max(now.last ?? 0, before.last ?? 0)
        guard top > 0, !now.isEmpty else { return nil }
        // Both run over the longer window's days, so a day lines up with its day.
        return (now.map { $0 / top }, before.map { $0 / top })
    }

    private func flowPair(_ reading: Reading, mask: String?, style: DSTextStyle) -> some View {
        HStack(alignment: .top, spacing: DS.Space.s6) {
            flowIn(reading, mask: mask, style: style)
            flowOut(reading, mask: mask, style: style)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    /// "In", never "In this month": Week · Month under the figures names the
    /// window already (user, 2026-12-07).
    private func flowIn(_ reading: Reading, mask: String?, style: DSTextStyle) -> some View {
        figure(String(localized: "In"),
               mask ?? (reading.flow.inUSD >= 0.5 ? "+" : "") + WalletValue.exactMoney(reading.flow.inUSD.rounded()),
               value: reading.flow.inUSD,
               tone: reading.flow.inUSD >= 0.5 ? DS.confirmInk : DS.textPrimary, style: style)
    }

    /// Out takes "−" as In takes "+" (design pass D9, owner 2026-12-10): one
    /// sign rule for both.
    private func flowOut(_ reading: Reading, mask: String?, style: DSTextStyle) -> some View {
        figure(String(localized: "Out"),
               mask ?? (reading.flow.outUSD >= 0.5 ? "−" : "") + WalletValue.exactMoney(reading.flow.outUSD.rounded()),
               value: reading.flow.outUSD, tone: DS.textPrimary, style: style)
    }

    /// A caption over a figure, at the Wallet pages' head: "In" over
    /// "+$270.43", as Places and Fees set theirs.
    private func figure(_ caption: String, _ words: String, value: Double, tone: Color,
                        style: DSTextStyle) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            Text(verbatim: caption)
                .dsText(.label15).foregroundStyle(DS.textSecondary)
                .lineLimit(1)
            Text(verbatim: words)
                .dsText(style).foregroundStyle(tone)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                // A figure that changes rolls, never pops (prd §1587).
                .contentTransition(.numericText(value: value))
        }
        .accessibilityElement(children: .combine)
    }

    /// "$58 less out than this time in November": the pace chart, spoken.
    private func compareLine(_ reading: Reading) -> String {
        guard let earlier = reading.earlierOut else { return "" }
        // The last window by name, as Statement and Places say it.
        let last = window == .week ? String(localized: "last week")
            : String(localized: "in \(FeedScreen.spendingLastWindow(.month))")
        // Whole dollars: a comparison is a size, not a receipt.
        let diff = (reading.flow.outUSD - earlier).rounded()
        // **IT SAYS WHAT IT COUNTS (2026-12-08 walk: "$786 more than this time
        // in November" here, "$1,147 more" on Statement):** this is money
        // out, every move of it; Statement's is spending, under "Spent".
        if diff == 0 { return String(localized: "The same out as this time \(last)") }
        let size = WalletValue.exactMoney(abs(diff))
        return diff > 0 ? String(localized: "\(size) more out than this time \(last)")
                        : String(localized: "\(size) less out than this time \(last)")
    }
}

/// **THE PACE, DRAWN (2026-12-07).** Money out so far in this window, a white
/// line ending at today, over the last window's whole run, grey and dotted.
/// Both start at the box's foot and share one scale, so where the white line
/// stands over the dotted one is how much more went out than by this time.
struct WalletPaceLines: View {
    /// Running totals as shares of the taller line's end, a value a day.
    let now: [Double]
    let before: [Double]
    /// **THE DOTTED LINE SAYS WHOSE IT IS (owner, 2026-12-11: "what are the
    /// two lines for").** Its window's name at its end, "November" or "Last
    /// week", in the dotted line's own grey; the white line is today's, and
    /// its dot says so. Nothing else is labelled.
    var beforeName: String? = nil

    static let height: CGFloat = 96

    /// The room a window's name takes beside the ring: "Last week" at
    /// `label15`, with a little air.
    static let nameBox = CGSize(width: 76, height: 22)

    /// Where the dotted line's name stands: its trailing edge and its middle
    /// height. Over the ring, then under it, at the ring's own edge; where
    /// either line crosses every one of those, the same heights a step to
    /// the left. Never on a line.
    static func namePlace(end: CGPoint, height: CGFloat,
                          dotted: [CGPoint], white: [CGPoint]) -> (trailing: CGFloat, y: CGFloat) {
        func clear(_ trailing: CGFloat, _ y: CGFloat) -> Bool {
            guard trailing >= nameBox.width, y >= 8, y <= height - 4 else { return false }
            let box = CGRect(x: trailing - nameBox.width, y: y - nameBox.height / 2,
                             width: nameBox.width, height: nameBox.height)
            return !crosses(dotted, box) && !crosses(white, box.insetBy(dx: -6, dy: -4))
        }
        for y in [end.y - 16, end.y + 16, end.y + 30, end.y + 44] where clear(end.x, y) {
            return (end.x, y)
        }
        // No room by the ring: the name hugs the dotted line itself, over it
        // or under it, as near the ring as it is clear. Loose in the chart it
        // read as the white line's name.
        for back in stride(from: CGFloat(24), through: 200, by: 8) {
            let trailing = end.x - back
            guard let on = level(dotted, at: trailing - nameBox.width / 2) else { continue }
            for y in [on - 18, on + 18] where clear(trailing, y) { return (trailing, y) }
        }
        return (end.x, max(8, end.y - 16))
    }

    /// A stroke's height at `x`, nil outside it.
    static func level(_ line: [CGPoint], at x: CGFloat) -> CGFloat? {
        for (a, b) in zip(line, line.dropFirst()) where min(a.x, b.x) <= x && x <= max(a.x, b.x) {
            return a.x == b.x ? a.y : a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x)
        }
        return nil
    }

    /// Whether a stroke through `line` passes through `box`.
    static func crosses(_ line: [CGPoint], _ box: CGRect) -> Bool {
        if line.count == 1, let only = line.first { return box.contains(only) }
        return zip(line, line.dropFirst()).contains { a, b in
            let lo = max(min(a.x, b.x), box.minX), hi = min(max(a.x, b.x), box.maxX)
            guard lo <= hi else { return false }
            let ys: (CGFloat, CGFloat)
            if a.x == b.x {
                ys = (min(a.y, b.y), max(a.y, b.y))
            } else {
                let at: (CGFloat) -> CGFloat = { a.y + (b.y - a.y) * ($0 - a.x) / (b.x - a.x) }
                ys = (min(at(lo), at(hi)), max(at(lo), at(hi)))
            }
            return ys.1 >= box.minY && ys.0 <= box.maxY
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How much of this period's line is drawn.
    @State private var drawn: CGFloat = 1
    /// The line has reached today: its dot is down.
    @State private var landed = true
    /// **THE LINE DRAWS ITSELF ONCE A DAY (delight pass, 2026-12-07):** the
    /// first time the page is opened that day, never on the visits after.
    @MainActor private static var drewOn: Date?

    var body: some View {
        GeometryReader { geo in
            let slots = max(now.count, before.count, 2)
            let step = geo.size.width / CGFloat(slots - 1)
            let dot: CGFloat = 8
            let point: (Int, Double) -> CGPoint = { i, share in
                CGPoint(x: CGFloat(i) * step, y: (geo.size.height - dot) * (1 - CGFloat(share)) + dot / 2)
            }
            ZStack {
                Path { path in
                    for (i, share) in before.enumerated() {
                        i == 0 ? path.move(to: point(i, share)) : path.addLine(to: point(i, share))
                    }
                }
                .stroke(DS.textTertiary, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round, dash: [1, 7]))
                if let last = before.indices.last {
                    // **THE DOTTED LINE ENDS IN A RING (owner, 2026-12-11: "on
                    // the transactions chart 'last week' you can't see well
                    // where it is placed").** The white line ends in a dot,
                    // the dotted one in a ring, and its name stands beside
                    // the ring, never loose over the chart.
                    let end = point(last, before[last])
                    Circle().stroke(DS.textTertiary, lineWidth: 2)
                        .frame(width: dot, height: dot)
                        .position(end)
                    if let beforeName {
                        // Over the ring, or under it when the ring is at the
                        // top or today's line ends where the name would sit.
                        // Never on the dotted line itself (2026-12-15).
                        // **NOR ACROSS A RISE BETWEEN TWO DAYS (2026-12-23).**
                        // The test read the dotted line's days, so a month
                        // that jumped in one day ran its riser straight
                        // through "November". Both lines are read as the
                        // strokes they are; where no height beside the ring
                        // is clear, the name hugs the dotted line, as near the ring as it can.
                        let dotted = before.indices.map { point($0, before[$0]) }
                        let white = now.indices.map { point($0, now[$0]) }
                        let spot = Self.namePlace(end: end, height: geo.size.height, dotted: dotted, white: white)
                        let y = spot.y
                        Text(verbatim: beforeName)
                            .dsText(.label15)
                            .foregroundStyle(DS.textSecondary)
                            .lineLimit(1)
                            .frame(width: spot.trailing, alignment: .trailing)
                            .position(x: spot.trailing / 2, y: y)
                    }
                }
                Path { path in
                    for (i, share) in now.enumerated() {
                        i == 0 ? path.move(to: point(i, share)) : path.addLine(to: point(i, share))
                    }
                }
                .trim(from: 0, to: drawn)
                .stroke(DS.textPrimary, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                if let last = now.indices.last {
                    Circle().fill(DS.textPrimary)
                        .frame(width: dot, height: dot)
                        .scaleEffect(landed ? 1 : 2.4)
                        .opacity(landed ? 1 : 0)
                        .position(point(last, now[last]))
                }
            }
        }
        // The line over it says the same fact in words ("$994 more than by
        // now in November"), so VoiceOver reads that once (prd §299).
        .accessibilityHidden(true)
        .onAppear {
            let today = Calendar.current.startOfDay(for: .now)
            guard !reduceMotion, now.count > 1, Self.drewOn != today else { return }
            Self.drewOn = today
            drawn = 0
            landed = false
            withAnimation(DS.Motion.draw.delay(ChartEntrance.lead)) { drawn = 1 }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(ChartEntrance.wipe + ChartEntrance.lead))
                withAnimation(DS.Motion.stamp) { landed = true }
                DSHaptic.selection()
            }
        }
    }
}
