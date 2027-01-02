import Foundation
import Observation

/// What your money earned, kept on this phone (`EarnedMonths`): the places
/// Earn lists, and Privacy Pools and Starfish, each by its own figure. The
/// Tide Pool pays its fees into what your share is worth and says no figure,
/// so it is not here.
@MainActor
@Observable
final class Earned {
    static let shared = Earned()
    private static let key = "earned.months.v1"
    /// Home's row is the only place that says it, so any of it counts.
    static let homeFloor = 0.005

    private var book: EarnedMonths.Book

    private init() {
        book = UserDefaults.standard.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(EarnedMonths.Book.self, from: $0) } ?? .init(start: .now)
    }

    /// The demo's own months, else what this phone counted.
    private var shown: EarnedMonths.Book { DemoMode.isActive ? Self.demo() : book }

    func places(month: Date = .now) -> [(name: String, usd: Double)] { EarnedMonths.places(shown, month: month) }
    /// What one place earned in a month, and what each part of Tacit did.
    func usd(at place: String, month: Date = .now) -> Double { places(month: month).first { $0.name == place }?.usd ?? 0 }
    func tacitParts(month: Date = .now) -> [String: Double] {
        EarnedMonths.parts(shown, of: TacitAccount.name, month: month)
    }
    func usd(month: Date = .now) -> Double { places(month: month).reduce(0) { $0 + $1.usd } }
    func months(now: Date = .now) -> [Spending.Month] {
        EarnedMonths.months(shown, now: now).map { Spending.Month(start: $0.start, usd: $0.usd) }
    }

    /// The day counting began, for the month it began in: that month's
    /// figure is not the whole month's.
    func began(month: Date = .now) -> Date? {
        Calendar.current.isDate(shown.start, equalTo: month, toGranularity: .month) ? shown.start : nil
    }

    /// Takes in what each place says now. Asked after every read of one, and
    /// cheap when nothing is new. Aave and Olla are taken in by their own read
    /// alone (`lend`): their figure carries no time of its own, and an old one
    /// noted as new would read as a fall, then as the same interest again.
    func note(lend: LendMove? = nil) {
        guard !DemoMode.isActive else { return }
        let next = EarnedMonths.noting((lend.map(Self.aave) ?? []) + Self.tacit() + Self.starfish() + Self.pools(), in: book)
        guard next != book else { return }
        book = next
        if let data = try? JSONEncoder().encode(next) { DefaultsWrite.set(data, forKey: Self.key) }
    }

    /// Delete everything takes the months too, and counting begins again.
    func forget() {
        book = .init(start: .now)
        DefaultsWrite.remove(Self.key)
    }

    // MARK: - What each place says

    private static func aave(_ lend: LendMove) -> [EarnedMonths.Source] {
        guard let account = lend.readFor?.lowercased() else { return [] }
        return AaveLend.markets.compactMap { m in
            let key = LendMove.key(m)
            // Olla's rate is read on Earn's page alone; what it earned is
            // read everywhere, so without one a high guess stands in.
            guard let price = lend.prices[m.symbol.lowercased()],
                  let rate = lend.rates[key] ?? (m.place == .olla ? 0.35 : nil),
                  let units = lend.lent[key].flatMap({ Decimal(string: $0) }), units > 0 else { return nil }
            let whole = { (d: Decimal) in NSDecimalNumber(decimal: d / pow(10, m.decimals)).doubleValue }
            let earned = lend.earned(m)
            return .init(id: "aave|\(account)|\(key)", place: m.placeName,
                         total: earned.flatMap { Decimal(string: $0.units) }.map(whole) ?? 0,
                         price: price, at: .now, since: earned?.since,
                         // Its figure is what is held above what went in, so a
                         // deposit from another wallet looks like interest.
                         // Three times today's rate is past any day's swing.
                         yearly: whole(units) * (rate * 3 + 0.01))
        }
    }

    private static func tacit() -> [EarnedMonths.Source] {
        let tacit = TacitAccount.shared
        guard let r = tacit.reading, let price = tacit.tacPrice else { return [] }
        let me = r.coSigner.lowercased()
        var out: [EarnedMonths.Source] = []
        if let since = r.earnedSince, let at = r.chainAsOf {
            out.append(.init(id: "tacit|\(me)", place: TacitAccount.name, total: r.earnedTAC ?? 0, price: price, at: at, since: since, part: "tac"))
        }
        // A share in no farm has earned nothing, and its zero under the same
        // farm's name would read as a claim.
        for farm in (r.farmed ?? []).filter({ $0.loose != true }) {
            out.append(.init(id: "farm|\(me)|\(farm.lpAsset)", place: TacitAccount.name, total: farm.pendingTAC, price: price,
                             at: r.asOf, claimed: true, part: "farm"))
        }
        return out
    }

    private static func starfish() -> [EarnedMonths.Source] {
        guard let r = TacitStarfish.shared.reading else { return [] }
        return r.held.compactMap { coin in
            guard let earned = coin.earned, let price = TacitStarfish.price(coin.symbol) else { return nil }
            return .init(id: "starfish|\(r.coSigner)|\(coin.symbol)", place: TacitAccount.name, total: earned, price: price, at: r.asOf, part: "starfish")
        }
    }

    private static func pools() -> [EarnedMonths.Source] {
        PrivateMoneyStore.shared.earnedSoFar.map {
            .init(id: "pools|\($0.account)|\($0.symbol)", place: PrivacyPoolsBridge.sourceName, total: $0.amount, price: $0.price, at: $0.at)
        }
    }

    // MARK: - The demo

    /// Within what the demo's own rows say they earned.
    /// `-earnedSample none|small|new` (DEBUG): nothing, cents, or a phone
    /// that began counting this month.
    private static func demo(now: Date = .now, calendar: Calendar = .current) -> EarnedMonths.Book {
        func month(_ back: Int) -> Date { calendar.date(byAdding: .month, value: -back, to: now) ?? now }
        var book = EarnedMonths.Book(start: month(3))
        let pools = PrivacyPoolsBridge.sourceName
        book.months = [EarnedMonths.key(month(2)): [pools: 0.61, "Aave": 0.07],
                       EarnedMonths.key(month(1)): [TacitAccount.name: 0.45, pools: 0.97, "Aave": 0.49],
                       EarnedMonths.key(now): [TacitAccount.name: 3.86, pools: 1.82, "Aave": 0.64]]
        book.parts = [EarnedMonths.key(now): ["farm": 2.70, "starfish": 0, "tac": 1.16]]
        #if DEBUG
        switch UserDefaults.standard.string(forKey: "earnedSample") {
        case "none": book.months = [:]
        case "small": book.months = [EarnedMonths.key(now): [TacitAccount.name: 0.04]]
        case "new":
            book.start = calendar.dateInterval(of: .month, for: now)?.start ?? now
            book.months = [EarnedMonths.key(now): [TacitAccount.name: 3.86]]
        default: break
        }
        #endif
        return book
    }
}
