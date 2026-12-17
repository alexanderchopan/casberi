import SwiftUI

/// THE WALLET'S CALENDAR (prd §1105): five weeks from the start of this one,
/// each renewal on its day as its face, in the Subscriptions tile's box
/// (Coming up's too until §1111 made that tile Subscriptions).
///
/// Five weeks is a month of renewals rounded out to whole weeks, so the box
/// never pages and nothing in it claims a horizontal drag the room's pager
/// owns.
///
/// **What you follow is the same calendar looking BACK (prd §1118)**: the five
/// weeks that END with this one, each follow's face on the days it posted.
/// The days after today stay quiet.
struct WalletCalendar: View {
    struct Mark: Identifiable, Equatable {
        let id: String
        let day: Date
        /// The name the face is drawn for: a seat's source, or a merchant.
        let face: String
        /// Rings the face in the attention hue: it needs you, or it carries a
        /// word (a price rise).
        var attention = false
        /// The thing's own picture (a feed's mark, prd §1144); nil draws the
        /// app's mark by `face`, else its letter.
        var url: String? = nil
        /// Draws beside the day's first face rather than under its count
        /// (Day's renewals, prd §1263), so a day an event also marks shows
        /// both.
        var pairs = false
    }

    let marks: [Mark]
    var now: Date = .now
    /// The five weeks ending with this one, not starting with it (what you follow).
    var looksBack = false
    /// The faces stacked behind a day's first when more than one marked it.
    /// Reading draws none (prd §1144, user: "i don't think we need to count
    /// the number of feeds per day").
    var counts = true
    // The dot cells, the picked day and the one-week form that the Feed's
    // Day strip wore are deleted with it (prd §1413): every calendar draws
    // its five weeks of faces, and none takes a tap.

    static let weeks = 5
    /// **THE CALENDAR AT THE ROWS' SCALE (user, 2026-12-14: "the calendar
    /// days look small in comparison to the row items … not cohesive").** A
    /// day's face is a row's face (30pt), its number a row's line (15pt), so
    /// the box and the list under it read as one size. Was 20pt faces and
    /// 10pt numbers in 27pt weeks.
    static let rowHeight: CGFloat = 40
    /// A row's face: the same mark the list under the calendar leads with.
    static let faceSize: CGFloat = DS.Face.row
    /// Two faces in one day: 42pt together with their gap.
    static let pairSize: CGFloat = 20

    var body: some View {
        let cal = Calendar.current
        let start = Self.start(now: now, calendar: cal, looksBack: looksBack)
        let today = cal.startOfDay(for: now)
        let days = (0..<(Self.weeks * 7)).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
        let byDay = Dictionary(grouping: marks) { cal.startOfDay(for: $0.day) }
        VStack(spacing: DS.Space.s1) {
            HStack(spacing: 0) {
                ForEach(Array(Self.weekdayLetters(cal).enumerated()), id: \.offset) { _, letter in
                    Text(verbatim: letter)
                        .dsText(.label15).foregroundStyle(DS.textTertiary)
                        .frame(maxWidth: .infinity)
                }
            }
            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                ForEach(0..<Self.weeks, id: \.self) { week in
                    GridRow {
                        ForEach(0..<7, id: \.self) { weekday in
                            let index = week * 7 + weekday
                            if index < days.count {
                                let day = days[index]
                                cell(day, index: index, today: today,
                                     marks: byDay[day] ?? [], calendar: cal)
                            }
                        }
                    }
                }
            }
        }
        // A figure reads as one sentence.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(spoken(start: start, calendar: cal)))
    }

    private func cell(_ day: Date, index: Int, today: Date, marks: [Mark],
                      calendar cal: Calendar) -> some View {
        let isToday = day == today
        // What the box is not about fades: the days gone, ahead; the days
        // still to come, looking back.
        let isPast = looksBack ? day > today : day < today
        let number = cal.component(.day, from: day)
        // The first of a month names its month, so the turn reads.
        let label = number == 1 && index > 0
            ? day.formatted(.dateTime.month(.abbreviated).day())
            : "\(number)"
        // A pairing mark under another face stands beside it (prd §1263).
        let partner = marks.first.flatMap { first in
            marks.dropFirst().first { $0.pairs && $0.face != first.face }
        }
        return ZStack {
            if let first = marks.first {
                // A dated thing TAKES its day (the box is 206pt, prd §919):
                // the face stands where the number would, the grid says which
                // day it is, and today keeps its tint as a ring.
                // **A CROWDED DAY IS ONE FACE WITH ITS COUNT (owner,
                // 2026-12-11, board C):** four renewals on one day stacked
                // three faces over the day and read as a smudge. The first
                // face takes the day, a white count sits on its corner, as an
                // app's badge does. (2026-12-07 moved a "2" off the side of a
                // face because beside it, it read as a date; on its corner it
                // reads as a count.)
                let more = counts && partner == nil ? marks.count : 1
                ZStack {
                    HStack(spacing: 2) {
                        SubscriptionFace(name: first.face, size: partner == nil ? Self.faceSize : Self.pairSize,
                                         url: first.url)
                            .overlay {
                                if marks.contains(where: \.attention) || isToday {
                                    Circle().strokeBorder(marks.contains(where: \.attention) ? DS.attention : DS.pickInk,
                                                          lineWidth: 2)
                                        .padding(-2)
                                }
                            }
                        if let partner {
                            SubscriptionFace(name: partner.face, size: Self.pairSize, url: partner.url)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if more > 1 { countBadge(more) }
                    }
                }
            } else {
                Text(verbatim: label)
                    .dsText(.label15)
                    .monospacedDigit()
                    .lineLimit(1)
                    .foregroundStyle(isToday ? DS.onPickInk : (isPast ? DS.textTertiary : DS.textSecondary))
                    .frame(minWidth: isToday ? Self.faceSize : nil, minHeight: isToday ? Self.faceSize : nil)
                    .background {
                        if isToday { Circle().fill(DS.pickInk) }
                    }
            }
        }
        .opacity(isPast ? 0.5 : 1)
        .frame(maxWidth: .infinity, minHeight: Self.rowHeight, maxHeight: Self.rowHeight)
    }

    /// How many marks share a day, on the first face's corner: black on
    /// white, as an app's badge, "9+" past nine.
    private func countBadge(_ count: Int) -> some View {
        Text(verbatim: count > 9 ? "9+" : "\(count)")
            .dsText(.dockCaption10).fontWeight(.bold).monospacedDigit()
            .foregroundStyle(Color.black)
            .minimumScaleFactor(0.7)
            .lineLimit(1)
            .frame(width: Self.badgeSize, height: Self.badgeSize)
            .background(Circle().fill(Color.white))
            .offset(x: Self.badgeSize / 2, y: -Self.badgeSize / 3)
            .accessibilityHidden(true)
    }

    /// The count's disc: two digits fit it at the calendar's caption rung.
    static let badgeSize: CGFloat = 15

    /// The first day of this week, in the person's own week; looking back,
    /// the first day of the week four before it.
    static func start(now: Date, calendar cal: Calendar, looksBack: Bool = false) -> Date {
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? cal.startOfDay(for: now)
        guard looksBack else { return thisWeek }
        return cal.date(byAdding: .day, value: -(weeks - 1) * 7, to: thisWeek) ?? thisWeek
    }

    /// The marks inside the five weeks, for a caller that counts them.
    static func window(now: Date, calendar cal: Calendar = .current, looksBack: Bool = false) -> DateInterval {
        let start = start(now: now, calendar: cal, looksBack: looksBack)
        let end = cal.date(byAdding: .day, value: weeks * 7, to: start) ?? start
        return DateInterval(start: start, end: end)
    }

    static func weekdayLetters(_ cal: Calendar) -> [String] {
        let symbols = cal.veryShortStandaloneWeekdaySymbols
        let first = cal.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    private func spoken(start: Date, calendar cal: Calendar) -> String {
        let window = Self.window(now: now, calendar: cal, looksBack: looksBack)
        let inside = marks.filter { window.contains($0.day) }.sorted { looksBack ? $0.day > $1.day : $0.day < $1.day }
        guard !inside.isEmpty else {
            return looksBack ? String(localized: "Nothing in the last five weeks")
                             : String(localized: "Nothing dated in the next five weeks")
        }
        let parts = inside.prefix(6).map {
            "\($0.face), \($0.day.formatted(.dateTime.month(.wide).day()))"
        }
        return ListFormatter.localizedString(byJoining: Array(parts))
    }
}

/// A subscription's or a dated row's face: the seat's own mark when it has
/// one, else the name's first letter on a quiet disc — never the blank `app`
/// square a merchant's name would fall to.
struct SubscriptionFace: View {
    let name: String
    var size: CGFloat = DS.Face.row
    /// The thing's own picture, where it has one (a feed's mark, prd §1118).
    var url: String? = nil
    /// An app's own rounded square where the face is the page's art (prd
    /// §1649, §1122); a row's lead stays round.
    var circular = true

    var body: some View {
        if let url {
            WatchFace(url: url, lettered: name, size: size)
        } else if let mark = Self.mark(for: name) {
            BridgeIcon(name: mark, size: size, circular: circular)
        } else if size > DS.Face.row {
            // A plan with no mark as a page's art (a gym, a club): the
            // letter grows with the face and takes the art's own corner, as
            // `WatchFace` letters a watched token (2026-12-05: a 12pt "G" sat
            // in a 120pt circle).
            Text(verbatim: initial)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(DS.textSecondary)
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: circular ? size / 2 : size * 0.225,
                                             style: .continuous).fill(DS.fillFaint))
                .accessibilityHidden(true)
        } else {
            Text(verbatim: initial)
                .dsText(.badgeInitial12).foregroundStyle(DS.textSecondary)
                .frame(width: size, height: size)
                .background(Circle().fill(DS.fillFaint))
                .accessibilityHidden(true)
        }
    }

    private var initial: String {
        String(name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased()
    }

    /// The name a mark is bundled under: the name as written, else without
    /// its web suffix, because a card's descriptor says "Netflix.com" where
    /// the mark is Netflix's (`ServiceIdentity.names`).
    static func mark(for name: String) -> String? {
        ([name] + ServiceIdentity.names(name).dropFirst()).first(where: BridgeIcon.hasMark)
    }
}
