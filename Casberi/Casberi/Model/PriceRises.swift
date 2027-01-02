import Foundation
import SwiftData

/// **A CHARGE THAT REPEATS AND WENT UP**, on any card or bank account that
/// names the shop. Apple Wallet lands its own row for one (`NotifySweep`'s
/// `.priceRose`), so this tells the others'. The warning is all there is: what
/// repeats is not listed anywhere, and each charge counts in the month as any
/// other does.
///
/// `found` is pure and reads `AppleWalletRoom` alone, so
/// `scripts/price-rises-selftest.sh` compiles both halves whole.
enum PriceRises {
    /// The shortest cadence believed. `AppleWalletRoom.recurringSeries`
    /// believes six days, and a weekly coffee that costs more is not a plan
    /// whose price rose.
    static let minCadenceDays = 25
    /// How far a charge before the latest may sit from their median and still
    /// read as the same price. A shop's bill moves; a plan's does not.
    static let steadyTolerance = 0.02
    static let monthlyDays = 25...35
    static let yearlyFromDays = 300

    /// One card's or account's charges, and the source its rows land under.
    struct Payer {
        var source: String
        var spends: [AppleWalletRoom.Spend]
    }

    struct Rise: Equatable {
        /// The merchant's key: what makes a rise told once.
        var id: String
        var name: String
        var was: Double
        var now: Double
        var currency: String
        var cadenceDays: Int
    }

    /// One shop, one key: a card's descriptor names the website where another
    /// names the service ("Netflix.com", "Netflix"), so a web suffix goes.
    static func key(_ name: String) -> String {
        let k = AppleWalletRoom.merchantKey(name)
        guard let dot = k.lastIndex(of: "."), dot > k.startIndex else { return k }
        let suffix = k[k.index(after: dot)...]
        guard (2...4).contains(suffix.count), suffix.allSatisfy(\.isLetter) else { return k }
        return String(k[..<dot])
    }

    /// Whether what repeats is one price, a month or longer apart. Every
    /// charge before the latest is within `steadyTolerance` of their median,
    /// so a rise on the latest is still the same plan.
    static func believes(_ series: AppleWalletRoom.Series) -> Bool {
        guard series.cadenceDays >= minCadenceDays else { return false }
        let earlier = series.charges.dropLast().map(\.amount)
        guard let median = AppleWalletRoom.median(earlier), median > 0 else { return false }
        return earlier.allSatisfy { abs($0 - median) <= median * steadyTolerance }
    }

    /// Every fresh rise, by shop. Two cards that both paid one shop are one,
    /// read off the card that paid it last. A shop any card of `told` paid is
    /// left out: that source says its own.
    static func found(_ payers: [Payer], told: String, now: Date) -> [Rise] {
        var last: [String: (date: Date, rise: Rise?)] = [:]
        var spoken: Set<String> = []
        for payer in payers {
            let series = AppleWalletRoom.recurringSeries(payer.spends, now: now)
            let creeps = AppleWalletRoom.creeps(series, now: now)
            for s in series where believes(s) {
                let k = key(s.merchant)
                guard !k.isEmpty else { continue }
                if payer.source == told { spoken.insert(k) }
                if let standing = last[k], standing.date >= s.last.date { continue }
                let was = creeps.first { key($0.merchant) == k && $0.currency == s.currency }?.was
                last[k] = (s.last.date, was.flatMap { was in
                    s.last.amount > was ? Rise(id: k, name: s.merchant, was: was, now: s.last.amount,
                                               currency: s.currency, cadenceDays: s.cadenceDays) : nil
                })
            }
        }
        return last.filter { !spoken.contains($0.key) }.compactMap(\.value.rise).sorted { $0.id < $1.id }
    }
}

/// The reading half: landed rows, and the notice.
@MainActor
enum PriceRisesSource {
    /// The sources whose charges name the shop.
    static let sources: [String] = [AppleWalletBridge.sourceName, WalletCards.privacySource, SimpleFINShape.source]

    private static var refreshedFor: String?

    /// Told once per new price, when Home's rows change: its own fetch, since
    /// Home's is bounded and a year of a busy card is past the bound.
    static func tell(_ context: ModelContext, key: String, now: Date = .now) {
        guard key != refreshedFor else { return }
        refreshedFor = key
        let members = sources
        let floor = now.addingTimeInterval(-Double(AppleWalletRoomSource.lookbackDays) * 86_400)
        let d = FetchDescriptor<Thing>(
            predicate: #Predicate<Thing> { members.contains($0.source) && $0.capturedAt >= floor },
            sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        let found = PriceRises.found(payers(((try? context.fetch(d)) ?? []).live),
                                     told: AppleWalletBridge.sourceName, now: now)
        for rise in found {
            let from = CardSpendRoom.money(rise.was, code: rise.currency)
            let to = CardSpendRoom.money(rise.now, code: rise.currency)
            let body = rise.cadenceDays >= PriceRises.yearlyFromDays ? String(localized: "\(from) to \(to) a year")
                : PriceRises.monthlyDays.contains(rise.cadenceDays) ? String(localized: "\(from) to \(to) a month")
                : String(localized: "\(from) to \(to)")
            Task { await Notifications.outcome(.priceRose, id: "price:\(rise.id):\(rise.now)", place: rise.name,
                                               body: body, mark: rise.name, awayOnly: false) }
        }
    }

    private static func payers(_ things: [Thing]) -> [PriceRises.Payer] {
        var out: [String: PriceRises.Payer] = [:]
        for thing in things where thing.kind == .transaction {
            guard let payer = SpendingSource.payer(of: thing), let amount = thing.priceValue,
                  let currency = thing.priceCurrency,
                  let merchant = thing.transferCounterparty, !merchant.isEmpty else { continue }
            out[payer, default: .init(source: thing.source, spends: [])].spends.append(.init(
                merchant: merchant, amount: abs(amount), currency: currency, date: thing.capturedAt,
                isSettled: !thing.tags.contains("Pending"), isRefund: thing.tags.contains("Refund")))
        }
        return out.sorted { $0.key < $1.key }.map(\.value)
    }
}
