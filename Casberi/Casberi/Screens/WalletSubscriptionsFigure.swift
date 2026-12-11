import SwiftUI

/// The Subscriptions tile's box (prd §1105, §1111): what the subscriptions
/// cost a month, one line, then the five weeks as a calendar with a face on
/// each renewal's day. It was Coming up's box (`WalletDueFigure`, §1078,
/// §1107), which also added up a month of bills and counted what waited on
/// you; those rows moved to Home with Coming up (§1111), and the bill
/// arithmetic went with them.
struct WalletSubscriptionsFigure: View {
    let subscriptions: [Subscriptions.Item]
    let monthly: Subscriptions.Total
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            // **THE HEAD EVERY WALLET PAGE HAS (2026-12-07):** it was a 24pt
            // sentence over a 12pt line. What the figure is, the figure,
            // then what Statement's "Subscriptions charged" line counts, so
            // the two pages are one fact apart, said.
            DSTypedHead(caption: String(localized: "Subscriptions a month"),
                        figure: mask ?? CardSpendRoom.money(monthly.monthly, code: "USD"),
                        line: line(mask: mask))
            WalletCalendar(marks: subscriptions.compactMap { item in
                item.next.map { .init(id: item.id, day: $0, face: item.name, attention: item.was != nil) }
            })
            // The head hugs what it holds now (`walletHeadHugs`).
            .padding(.top, DS.Space.s3)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    /// What the cards charged for them so far this month, when Statement
    /// has read it, then what they cost a year; else how many there are.
    var charged: Double? = nil

    private func line(mask: String?) -> String {
        var parts: [String] = []
        // **THE LINE NEVER REPEATS THE FIGURE (owner, 2026-12-11, board C):**
        // "$350.99 charged in December" under $350.99 said one number twice.
        // What the cards charged stays where it differs from the figure.
        if mask == nil, let charged, charged > 0, abs(charged - monthly.monthly) >= 0.01 {
            let month = Date.now.formatted(.dateTime.month(.wide))
            parts.append(String(localized: "\(CardSpendRoom.money(charged, code: "USD")) charged in \(month)"))
        } else if monthly.counted == 0 || charged == nil {
            parts.append(String(localized: "\(subscriptions.count) subscriptions"))
        }
        if monthly.counted > 0 {
            parts.append(String(localized: "\(mask ?? CardSpendRoom.money(monthly.yearly, code: "USD")) a year"))
        }
        return parts.joined(separator: " · ")
    }
}
