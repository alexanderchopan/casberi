import SwiftUI

/// **EARNED: WHAT YOUR MONEY MADE THIS MONTH.** A page of Statement's, as
/// Places and Round-ups are, and a bubble on Home once it comes to a dollar.
/// It says what was paid to you and never what a price did. Putting money to
/// work is Earn's, one line down.
extension FeedScreen {

    /// Statement's month, for its Earned line: nil under a cent, on a week,
    /// and on an app's or another wallet's statement, since it is yours.
    var statementEarned: Double? {
        guard selectedSeat == nil, selectedWallet == nil, walletFollowingOnly == nil,
              SpendingReading.shared.window == .month || SpendingReading.shared.month != nil else { return nil }
        let usd = Earned.shared.usd(month: earnedMonth)
        return usd >= 0.005 ? usd : nil
    }

    /// The month Statement has open, else this one.
    private var earnedMonth: Date { SpendingReading.shared.month ?? .now }

    /// "in December", or "since Dec 27" in the month this phone began
    /// counting: that figure is not the whole month's.
    static func earnedWhen(_ month: Date) -> String {
        if let began = Earned.shared.began(month: month) {
            return String(localized: "since \(began.formatted(.dateTime.month(.abbreviated).day()))")
        }
        return String(localized: "in \(month.formatted(.dateTime.month(.wide)))")
    }

    var walletEarnedFigure: some View {
        let earned = Earned.shared
        let month = earnedMonth
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        let usd = earned.usd(month: month)
        let months = earned.months()
        let charted = months.count > 1 && SpendingReading.shared.month == nil && !typeSize.isAccessibilitySize
        return DSOpening(wide: charted) {
            DSTypedHead(caption: String(localized: "Earned \(Self.earnedWhen(month))"),
                        figure: usd < 0.005 ? String(localized: "Nothing yet") : mask ?? AppleWalletRoom.money(usd, "USD"))
            if charted {
                StatementMonthBars(months: months, mask: mask, onOpen: nil, said: Text("Earned each month"))
                    .frame(height: StatementMonthBars.height)
            }
        }
        .dsOpeningEdge()
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    /// A place's rate today, over what is in it, as Earn says it. None on a
    /// past month: that is not the rate it earned at.
    static func earnedRate(_ place: String, month: Date) -> String? {
        guard Calendar.current.isDate(month, equalTo: .now, toGranularity: .month) else { return nil }
        switch place {
        case TacitAccount.name:
            let tacit = TacitAccount.shared
            guard let r = tacit.reading else { return nil }
            let farms = (r.farmed ?? []).compactMap { held in
                tacit.farms.flatMap { all in
                    all.pools.first { $0.lpAsset == held.lpAsset }.flatMap { TacitFarms.rate($0, in: all) }
                }
            }
            return MoveLendSentence<EmptyView>.farmSpan(((r.privateTAC ?? 0) > 0 ? [tacit.earnRate(r)].compactMap { $0 } : []) + farms)
        case PrivacyPoolsBridge.sourceName:
            return MoveLendSentence<EmptyView>.rateSpan(PrivateMoneyStore.shared.heldRates)
        default:
            let lend = LendMove.holdings
            return MoveLendSentence<EmptyView>.rateSpan(AaveLend.markets.filter { $0.placeName == place && (Decimal(string: lend.lent[LendMove.key($0)] ?? "") ?? 0) > 0 }
                .compactMap { lend.rates[LendMove.key($0)] })
        }
    }

    /// Each place and what it made, then the way to put more to work.
    @ViewBuilder
    var walletEarnedPlaces: some View {
        let places = Earned.shared.places(month: earnedMonth)
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        if !places.isEmpty {
            walletCard(String(localized: "By place"), glyph: WalletSection.earned.glyph) {
                ForEach(places, id: \.name) { place in
                    DSFeedRow(name: place.name, line: Self.earnedRate(place.name, month: earnedMonth).map { Text(verbatim: $0) }) {
                        BridgeIcon(name: place.name, size: DS.Face.row, circular: true)
                    } trailing: {
                        Text(verbatim: mask ?? AppleWalletRoom.money(place.usd, "USD"))
                            .dsText(.price20).monospacedDigit().foregroundStyle(DS.textPrimary)
                    }
                    .accessibilityElement(children: .combine)
                    .walletListRow()
                }
            }
        }
        // The bars' sums, where the type is too large to stand over a bar.
        let months = Earned.shared.months()
        if typeSize.isAccessibilitySize, months.count > 1, SpendingReading.shared.month == nil {
            walletCard(String(localized: "By month"), glyph: WalletSection.spending.glyph, bubbled: false) {
                ForEach(months.dropLast().reversed(), id: \.start) { month in
                    AccountLine(label: month.start.formatted(.dateTime.month(.wide)),
                                value: mask ?? AppleWalletRoom.money(month.usd, "USD"), ink: DS.textPrimary)
                        .walletListRow()
                }
            }
        }
        Section {
            // Earn's own first page, as Move's menu opens it: no place picked.
            statementDoor(String(localized: "Earn more")) {
                DSHaptic.selection()
                chrome.moveAsk = MoveMenu.Verb.earn.rawValue
                chrome.moveTray = true
            }
        }
    }

    /// Home's: "$6.32 in December", from the places that paid it.
    var homeEarnedLine: some View {
        let places = Earned.shared.places()
        let money = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : AppleWalletRoom.money(Earned.shared.usd(), "USD")
        let when = Self.earnedWhen(.now)
        return HomeTold(title: WalletSection.earned.label,
                        words: Text("\(HomeThread.figure(money)) \(when)"),
                        said: "\(WalletSection.earned.label), \(money) \(when)",
                        grows: false, open: { homeAsk(.earned(HomeChat.thisMonth())) }) {
            if places.count == 1 { BridgeIcon(name: places[0].name, size: DS.Face.row, circular: true) }
            else { HomeMarkCluster(marks: places.map(\.name)) }
        }
    }
}
