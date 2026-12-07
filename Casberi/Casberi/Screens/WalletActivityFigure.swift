import SwiftUI

/// **ACTIVITY'S BOX: WHAT WENT OUT AND WHAT CAME IN (prd §2039, retiring
/// §1480 item 3's count).** "27 transactions this month" said how busy the
/// money was, never how much moved, over a month of empty bars on the 2nd.
/// The box leads with the window's money out and in, the line says it
/// against the last window to the same point and keeps the count, and the
/// bars are the dollars out each day, today's in the primary ink, the days
/// still ahead an empty floor. Week · Month as slim words, as Spending's box
/// (§942, §1468).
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

        static func == (a: Reading, b: Reading) -> Bool {
            a.total == b.total && a.flow == b.flow && a.earlierOut == b.earlierOut && a.days.count == b.days.count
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
        if let last = calendar.date(byAdding: unit, value: -1, to: span.start) {
            let cut = last.addingTimeInterval(into)
            // Only once the record reaches that far back: a young record has
            // nothing to compare, and "$0 last month" would be a false fact.
            if let oldest = entries.map(\.at).min(), oldest <= last {
                earlierOut = WalletActivityMoney.flow(entries.filter { $0.at >= last && $0.at <= cut }).outUSD
            }
        }
        return Reading(days: days, total: inside.count, flow: WalletActivityMoney.flow(inside),
                       earlierOut: earlierOut)
    }

    var body: some View {
        let reading = Self.read(entries, window: window)
        // Dollars out where any day spent; a window of unpriced moves
        // (tokens alone) keeps the count's bars, never an empty floor.
        let byMoney = reading.days.contains { $0.out > 0 }
        let busiest = max(byMoney ? 0.01 : 1, reading.days.map { byMoney ? $0.out : Double($0.count) }.max() ?? 1)
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s6) {
                figure(window == .week ? String(localized: "Out this week") : String(localized: "Out this month"),
                       WalletValue.payment(reading.flow.outUSD), tone: DS.textPrimary)
                figure(String(localized: "In"),
                       reading.flow.inUSD > 0 ? "+" + WalletValue.payment(reading.flow.inUSD) : WalletValue.payment(0),
                       tone: reading.flow.inUSD > 0 ? DS.confirmInk : DS.textPrimary)
            }
            Text(verbatim: compareLine(reading))
                .dsText(.subhead12).foregroundStyle(DS.textTertiary)
                .lineLimit(1)
            GeometryReader { geo in
                HStack(alignment: .bottom, spacing: window == .week ? DS.Space.s2 : 2) {
                    ForEach(Array(reading.days.enumerated()), id: \.offset) { _, day in
                        let isToday = Calendar.current.isDateInToday(day.day)
                        let value = byMoney ? day.out : Double(day.count)
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(day.ahead ? DS.fillFaint
                                  : (isToday ? DS.textPrimary : DS.textTertiary.opacity(0.55)))
                            .frame(height: day.ahead ? 3
                                   : max(3, geo.size.height * CGFloat(value / busiest)))
                    }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .padding(.top, DS.Space.s2)
            .accessibilityElement()
            .accessibilityLabel(Text(byMoney ? "Money out each day" : "Transactions each day"))
            HStack(spacing: DS.Space.s4) {
                // Yours · Everything leads the foot (prd §1526).
                WalletWhoseSwitch()
                // The window trails the line (prd §1731).
                Spacer(minLength: 0)
                DSRangeChips(ranges: Spending.Window.allCases, range: window,
                             label: { $0 == .week ? String(localized: "Week") : String(localized: "Month") },
                             slim: true, reads: true) { picked in
                    withAnimation(DS.Motion.standard) { windowRaw = picked.rawValue }
                }
                .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.top, DS.Space.s2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// A caption over a figure: "Out this month" over "$270.43".
    private func figure(_ caption: String, _ value: String, tone: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: caption)
                .dsText(.label12).foregroundStyle(DS.textSecondary)
                .lineLimit(1)
            Text(verbatim: value)
                .dsText(.heading24).foregroundStyle(tone)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                // A figure that changes rolls, never pops (prd §1587).
                .contentTransition(.numericText())
        }
        .accessibilityElement(children: .combine)
    }

    /// "$58 less out than by now last month"; the count while there is
    /// nothing to compare (the line is one line, and the money leads).
    private func compareLine(_ reading: Reading) -> String {
        let n = reading.total
        let count = n == 1 ? String(localized: "1 transaction") : String(localized: "\(n) transactions")
        guard let earlier = reading.earlierOut else { return count }
        // The last window by name, as Statement and Places say it.
        let last = window == .week ? String(localized: "last week")
            : String(localized: "in \(FeedScreen.spendingLastWindow(.month))")
        // Whole dollars: a comparison is a size, not a receipt.
        let diff = (reading.flow.outUSD - earlier).rounded()
        if diff == 0 { return String(localized: "The same out as by now \(last)") }
        let size = WalletValue.exactMoney(abs(diff))
        return diff > 0 ? String(localized: "\(size) more out than by now \(last)")
                        : String(localized: "\(size) less out than by now \(last)")
    }
}
