import SwiftUI

/// **PLACES: ONE SOFT LINE YOU CAN SLIDE ALONG (2026-12-07, canvas mockup 6).**
/// A caption, the figure, the line against the last window, then what the
/// window had spent at places by each day — a smooth line with a soft fill,
/// the last window's whole line grey behind it. Press and slide: the figure,
/// the caption and the comparison follow the day under the finger, a grey
/// dot rides last month's line, and letting go returns to today. Less than
/// last time is the good direction, so it takes `DS.confirmInk`; more stays
/// grey (§83: no alarm for spending).
struct PlacesLineFigure: View {
    let page: Spending.Reading
    let window: Spending.Window
    /// The month on show, nil for the live window.
    let month: Date?
    @State private var day: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        let at = SpendingReading.clock(month: month, now: .now)
        let shown = Self.shown(page, day: day)
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            Text(verbatim: Self.caption(page, window: window, day: day, now: at))
                .dsText(.fact15).foregroundStyle(DS.textSecondary).lineLimit(1)
            Text(verbatim: mask ?? AppleWalletRoom.money(shown, "USD"))
                .dsText(.price40).monospacedDigit().foregroundStyle(DS.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText(value: shown))
                .animation(reduceMotion ? nil : DS.Motion.glide, value: shown)
            if mask == nil, let against = Self.against(page, window: window, day: day, now: at,
                                                        live: month == nil) {
                Text(verbatim: against.words)
                    .dsText(.fact15).fontWeight(.semibold)
                    .foregroundStyle(against.less ? DS.confirmInk : DS.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            if page.restRunning.count > 1 || !page.lastRestRunning.isEmpty {
                // The line takes the height the Wallet's fixed box leaves,
                // as every page's chart does (the template, 2026-12-07).
                GeometryReader { geo in
                TokenChartPlot(chart: TokenChart(closes: page.restRunning, price: page.rest, change: 0),
                               accent: DS.textPrimary, height: geo.size.height, pulses: false,
                               lineWidth: 3, fillOpacity: 0.12,
                               endpointDot: day == nil, fillsToLow: true,
                               behind: page.lastRestRunning,
                               xSpan: Double(max(page.windowDays - 1, 1)),
                               monotone: true,
                               cursorIndex: day,
                               // Under Hide balances the line still draws,
                               // and says no figure when slid.
                               onScrub: mask == nil ? { day = $0 } : nil)
                }
                    .frame(minHeight: 0, maxHeight: .infinity)
                    .layoutPriority(-1)
                    .padding(.top, DS.Space.s3)
                    .padding(.trailing, 4)
                    .accessibilityElement()
                    .accessibilityLabel(Text("Spent at places, day by day"))
                HStack(spacing: DS.Space.s4) {
                    Self.key(Self.windowName(window, now: at, last: false), ink: DS.textPrimary)
                    Self.key(Self.windowName(window, now: at, last: true), ink: DS.textTertiary)
                    Spacer(minLength: 0)
                    if mask == nil, page.restRunning.count > 1 {
                        Text("Slide to look back")
                            .foregroundStyle(DS.textTertiary)
                    }
                }
                .dsText(.subhead12).foregroundStyle(DS.textSecondary)
                .lineLimit(1)
                .padding(.top, DS.Space.s2)
                .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // A new window or month starts at today again.
        .onChange(of: page.windowDays) { day = nil }
        .onChange(of: month) { day = nil }
    }

    /// A line's name in the key: a short bar in its ink, then its words.
    private static func key(_ words: String, ink: Color) -> some View {
        HStack(spacing: 6) {
            Capsule().fill(ink).frame(width: 16, height: 4)
            Text(verbatim: words)
        }
    }

    /// The figure: today's total at rest, the day's running total when slid.
    static func shown(_ page: Spending.Reading, day: Int?) -> Double {
        guard let day, page.restRunning.indices.contains(day) else { return page.rest }
        return page.restRunning[day]
    }

    /// The date of the window's day `i`.
    static func date(_ i: Int, window: Spending.Window, now: Date) -> Date? {
        guard let start = Spending.bounds(window, now: now)?.start else { return nil }
        return Calendar.current.date(byAdding: .day, value: i, to: start)
    }

    /// The same day in the last window: a month back, or a week.
    static func lastDate(_ date: Date, window: Spending.Window) -> Date? {
        Calendar.current.date(byAdding: window == .month ? .month : .weekOfYear, value: -1, to: date)
    }

    static func short(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }

    /// "Spent at places this month", or "By Dec 14" when slid.
    static func caption(_ page: Spending.Reading, window: Spending.Window, day: Int?, now: Date) -> String {
        if let day, let date = date(day, window: window, now: now) {
            return String(localized: "By \(short(date))")
        }
        switch window {
        case .month: return String(localized: "Spent at places this month")
        case .week:  return String(localized: "Spent at places this week")
        }
    }

    /// The key's names: "December" and "November", or "This week" and
    /// "Last week".
    static func windowName(_ window: Spending.Window, now: Date, last: Bool) -> String {
        switch window {
        case .month:
            let date = last ? (Calendar.current.date(byAdding: .month, value: -1, to: now) ?? now) : now
            return date.formatted(.dateTime.month(.wide))
        case .week:
            return last ? String(localized: "Last week") : String(localized: "This week")
        }
    }

    /// The comparison. At rest it is Home's own sentence (`spendingAgainst`);
    /// slid, the same words against the last window's running total on the
    /// same day ("$120 less than by Nov 14"). `less` is true only when the
    /// words say less, never "about the same".
    static func against(_ page: Spending.Reading, window: Spending.Window, day: Int?,
                        now: Date, live: Bool) -> (words: String, less: Bool)? {
        if let day, page.restRunning.indices.contains(day), !page.lastRestRunning.isEmpty,
           let date = date(day, window: window, now: now),
           let last = lastDate(date, window: window) {
            let mine = page.restRunning[day]
            let theirs = page.lastRestRunning[min(day, page.lastRestRunning.count - 1)]
            return compare(mine, theirs, name: String(localized: "by \(short(last))"))
        }
        guard day == nil, let earlier = page.earlierRest else { return nil }
        let words = FeedScreen.spendingAgainst(page.rest, earlier: earlier, window: window,
                                               now: now, point: live)
        return (words, less(page.rest, earlier))
    }

    static func compare(_ mine: Double, _ theirs: Double, name: String) -> (words: String, less: Bool) {
        let diff = mine - theirs
        if same(mine, theirs) {
            return (String(localized: "about the same as \(name)"), false)
        } else if diff < 0 {
            return (String(localized: "\(AppleWalletRoom.money(-diff, "USD")) less than \(name)"), true)
        }
        return (String(localized: "\(AppleWalletRoom.money(diff, "USD")) more than \(name)"), false)
    }

    /// Within `spendingSameShare`, the two read as the same (prd §1468).
    static func same(_ a: Double, _ b: Double) -> Bool {
        abs(a - b) < 1 || abs(a - b) <= max(a, b) * FeedScreen.spendingSameShare
    }

    static func less(_ a: Double, _ b: Double) -> Bool { a < b && !same(a, b) }
}
