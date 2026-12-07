import SwiftUI

/// **ACTIVITY'S BOX: WHAT WENT OUT AND WHAT CAME IN (prd §2039, retiring
/// §1480 item 3's count).** "27 transactions this month" said how busy the
/// money was, never how much moved, over a month of empty bars on the 2nd.
/// The box leads with the window's money out and in, the line says it
/// against the last window to the same point and keeps the count. No bars
/// since 2026-12-07: the days below stand on slips with their totals.
/// Week · Month as slim words, as Spending's box (§942, §1468).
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
        let earlierLess = reading.earlierOut.map { reading.flow.outUSD < $0 - 0.5 } ?? false
        // **NO CHART (2026-12-07).** The user: "should or shouldn't we have a
        // chart … if not then we just have in and out." The bars drew one
        // tall day and a floor of blanks on a record of small moves, and the
        // days under the box now stand on their own slips, each with its
        // total, so the box says the two figures and the line between them.
        // In, then Out, as a statement reads (user, 2026-12-07: "shouldn't in
        // come before out?"); the comparison stays under Out, whose it is.
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            // "In", never "In this month": Week · Month under it names the
            // window already (user, 2026-12-07).
            figure(String(localized: "In"),
                   reading.flow.inUSD > 0 ? "+" + WalletValue.payment(reading.flow.inUSD) : WalletValue.payment(0),
                   value: reading.flow.inUSD,
                   tone: reading.flow.inUSD > 0 ? DS.confirmInk : DS.textPrimary)
            figure(String(localized: "Out"),
                   WalletValue.payment(reading.flow.outUSD), value: reading.flow.outUSD, tone: DS.textPrimary)
                .padding(.top, DS.Space.s3)
            // Less out than last time is the good direction (as Places says it).
            Text(verbatim: compareLine(reading))
                .dsText(.fact15).foregroundStyle(earlierLess ? DS.confirmInk : DS.textSecondary)
                .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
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
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// A caption over a figure, at the Wallet pages' head: "In" over
    /// "+$270.43", as Places and Fees set theirs.
    private func figure(_ caption: String, _ words: String, value: Double, tone: Color) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            Text(verbatim: caption)
                .dsText(.fact15).foregroundStyle(DS.textSecondary)
                .lineLimit(1)
            Text(verbatim: words)
                .dsText(.price40).foregroundStyle(tone)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                // A figure that changes rolls, never pops (prd §1587).
                .contentTransition(.numericText(value: value))
        }
        .accessibilityElement(children: .combine)
    }

    /// "$58 less than by now last month", under Out, whose it is; the count while there is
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
        if diff == 0 { return String(localized: "The same as by now \(last)") }
        let size = WalletValue.exactMoney(abs(diff))
        return diff > 0 ? String(localized: "\(size) more than by now \(last)")
                        : String(localized: "\(size) less than by now \(last)")
    }
}
