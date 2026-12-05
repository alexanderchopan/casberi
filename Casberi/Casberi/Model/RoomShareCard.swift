import Foundation

/// A room's own share card (docs/specs/social-spec.md section 6, item 3): a week on
/// GitHub — a figure the room can stand behind, drawn
/// by the same `ShareCardView` a thing's card is, reached by one door row
/// under the room's tiles.
///
/// Every figure here is READ, never estimated (§83): GitHub's week is the
/// contribution calendar GitHub itself serves, and when that calendar cannot
/// be read the card says what the room holds instead — the rows that landed
/// this week — rather than a count it guessed.
enum RoomShareCard {

    /// What the door hands the tray: the room's name and the rows' bare
    /// facts, copied out on the tap so the sheet never holds a `Thing`.
    struct Input: Identifiable, Hashable {
        let source: String
        /// (when, title) per row, newest first.
        let rows: [Row]
        var id: String { source }

        struct Row: Hashable {
            let at: Date
            let title: String
        }
    }

    /// The rooms that offer a card, and the door's word for each.
    static func doorLabel(source: String) -> String? {
        switch source {
        case "GitHub":   return "Share this week"
        default:         return nil
        }
    }

    /// The card. nil when the room cannot honestly draw one.
    @MainActor
    static func model(_ input: Input, now: Date = .now) async -> ShareCard.Model? {
        switch input.source {
        case "GitHub":   return await gitHubWeek(input, now: now)
        default:         return nil
        }
    }

    // MARK: GitHub

    /// GitHub's own contribution calendar when the store holds one; else
    /// what the room holds — the rows that landed this week — under a
    /// caption that says which of the two it is. Never a contribution count
    /// the app did not read.
    @MainActor
    private static func gitHubWeek(_ input: Input, now: Date) async -> ShareCard.Model? {
        await GitHubGraphStore.shared.refreshIfStale()
        let name = BridgeCatalog.seatName(forSource: "GitHub")
        if let year = GitHubGraphStore.shared.year {
            let counts = lastSevenDays(of: year, now: now)
            if counts.count == 7 {
                return ShareCard.Model(source: "GitHub", sourceName: name, author: nil,
                                       day: weekRange(now: now), title: "", words: "",
                                       link: nil, artURL: nil, faceURL: nil,
                                       figure: String(counts.reduce(0, +)),
                                       caption: String(localized: "contributions this week"),
                                       bars: counts)
            }
        }
        let landed = perDay(input.rows, now: now) { _ in 1 }
        let total = landed.reduce(0, +)
        guard total > 0 else { return nil }
        return ShareCard.Model(source: "GitHub", sourceName: name, author: nil,
                               day: weekRange(now: now), title: "", words: "",
                               link: nil, artURL: nil, faceURL: nil,
                               figure: String(total),
                               caption: String(localized: "landed from GitHub this week"),
                               bars: landed)
    }

    /// The last seven days of the calendar, today last. A day carries its
    /// date when GitHub served it; the synthetic demo year does not, so the
    /// position in the grid stands in — the grid's last column is this week,
    /// and today's offset in it is the same arithmetic `ContributionYear.from`
    /// laid it out with.
    static func lastSevenDays(of year: ContributionYear, now: Date,
                              calendar: Calendar = .current) -> [Int] {
        let days = year.weeks.flatMap(\.days)
        guard !days.isEmpty else { return [] }
        if days.contains(where: { $0.date != nil }) {
            let start = calendar.startOfDay(for: now)
            var out = [Int](repeating: 0, count: 7)
            for day in days {
                guard let date = day.date else { continue }
                let back = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: start).day ?? -1
                if back >= 0 && back < 7 { out[6 - back] = day.count }
            }
            return out
        }
        let weekday = calendar.component(.weekday, from: now)
        let offsetIntoWeek = (weekday - calendar.firstWeekday + 7) % 7
        let todayIndex = min(days.count - 1, (year.weeks.count - 1) * 7 + offsetIntoWeek)
        let from = max(0, todayIndex - 6)
        return Array(days[from...todayIndex].map(\.count))
    }

    /// "Sep 18 – 24", the seven days the card counts.
    static func weekRange(now: Date, calendar: Calendar = .current) -> String {
        let start = calendar.date(byAdding: .day, value: -6, to: now) ?? now
        let f = DateIntervalFormatter()
        f.calendar = calendar
        f.dateStyle = .medium
        f.timeStyle = .none
        return f.string(from: start, to: now)
    }

    /// A value per day for the last seven days, today last; a row outside
    /// the week, or one `value` declines, counts nothing.
    static func perDay(_ rows: [Input.Row], now: Date, calendar: Calendar = .current,
                       value: (Input.Row) -> Int?) -> [Int] {
        var out = [Int](repeating: 0, count: 7)
        let start = calendar.startOfDay(for: now)
        for row in rows {
            let back = calendar.dateComponents([.day], from: calendar.startOfDay(for: row.at), to: start).day ?? -1
            guard back >= 0 && back < 7, let v = value(row) else { continue }
            out[6 - back] += v
        }
        return out
    }
}
