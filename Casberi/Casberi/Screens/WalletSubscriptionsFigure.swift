import SwiftUI

/// The Subscriptions tile's box: what the subscriptions
/// cost a month, then the five weeks as a calendar with a face on
/// each renewal's day. It was Coming up's box (`WalletDueFigure`), which also added up a month of bills and counted what waited on
/// you; those rows moved to Home with Coming up, and the bill
/// arithmetic went with them.
struct WalletSubscriptionsFigure: View {
    let subscriptions: [Subscriptions.Item]
    let monthly: Subscriptions.Total
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        DSOpening(wide: true, spacing: DS.Space.s1) {
            // The figure alone: the yearly sum and what the cards charged
            // this month were two more totals under it, and Statement says
            // the second.
            DSTypedHead(caption: String(localized: "Subscriptions a month"),
                        figure: mask ?? CardSpendRoom.money(monthly.monthly, code: "USD"))
            WalletCalendar(marks: subscriptions.compactMap { item in
                item.next.map { .init(id: item.id, day: $0, face: item.name, attention: item.was != nil) }
            })
            // The head hugs what it holds now (`walletHeadHugs`).
            .padding(.top, DS.Space.s3)
        }
        .dsOpeningEdge()
        .accessibilityElement(children: .combine)
    }
}
