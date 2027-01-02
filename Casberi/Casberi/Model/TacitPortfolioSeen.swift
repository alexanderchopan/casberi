import Foundation
import Observation

/// What the Tacit portfolio last showed you (`TacitPortfolio`), on this phone.
@MainActor @Observable
final class TacitPortfolioSeen {
    static let shared = TacitPortfolioSeen()
    private static let key = "tacit.portfolio.seen.v1"

    private var seen: TacitPortfolio.Seen
    /// The demo's money is not yours, so looking at it is kept nowhere.
    private var demoSeen = TacitPortfolio.Seen()

    private init() {
        seen = UserDefaults.standard.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(TacitPortfolio.Seen.self, from: $0) } ?? .init()
    }

    /// Your own Tacit account is open here: one another wallet opened is only
    /// a wallet you follow, and has no portfolio.
    static var stands: Bool { TacitAccount.shared.connected && TacitAccount.shared.isMine }

    /// What you have earned so far, by token, and the farms that stop paying.
    static var now: TacitPortfolio.Now? {
        let tacit = TacitAccount.shared
        guard stands, let r = tacit.reading else { return nil }
        var earned: [String: Double] = [:]
        // Each place by itself, and none that is not read: a sum falls when a
        // part of it is only missing.
        if let e = r.earnedTAC { earned["private|TAC"] = e }
        if let farmed = r.farmed { earned["farm|TAC"] = farmed.filter { $0.loose != true }.reduce(0) { $0 + $1.pendingTAC } }
        for coin in TacitStarfish.shared.held { if let e = coin.earned { earned["starfish|" + coin.symbol] = e } }
        return .init(account: r.coSigner.lowercased(), earned: earned, endings: tacit.farmAsks.map {
            .init(pair: $0.pair, day: $0.endsAt.formatted(.dateTime.month(.abbreviated).day()), ended: $0.ended)
        })
    }

    var news: TacitPortfolio.News {
        guard let now = Self.now else { return .none }
        let prices = Set(now.earned.keys.map(TacitPortfolio.token)).reduce(into: [String: Double]()) { $0[$1] = TacitStarfish.price($1) }
        return TacitPortfolio.news(now, seen: DemoMode.isActive ? demoSeen : seen, prices: prices)
    }

    /// The bubble's words.
    var words: String {
        switch news {
        case .none: Self.title
        case .earned(let amount, let symbol):
            BalancePrivacy.shared.withheld ? String(localized: "You earned \(symbol)")
                : String(localized: "You earned \(TacitStarfish.amountText(amount, symbol))")
        case .ending(let farm):
            farm.ended ? String(localized: "\(farm.pair) stopped paying \(farm.day)")
                : String(localized: "\(farm.pair) stops paying \(farm.day)")
        }
    }

    static var title: String { String(localized: "Tacit portfolio") }

    /// The page is open: what it shows is no longer news.
    func look() {
        guard let now = Self.now else { return }
        keep(TacitPortfolio.looked(now))
    }

    /// A figure fell since you looked (`TacitPortfolio.settled`).
    func settle() {
        guard let now = Self.now else { return }
        keep(TacitPortfolio.settled(DemoMode.isActive ? demoSeen : seen, now: now))
    }

    private func keep(_ next: TacitPortfolio.Seen) {
        if DemoMode.isActive { if next != demoSeen { demoSeen = next }; return }
        guard next != seen else { return }
        seen = next
        if let data = try? JSONEncoder().encode(next) { DefaultsWrite.set(data, forKey: Self.key) }
    }

    func forget() {
        seen = .init()
        DefaultsWrite.remove(Self.key)
    }
}
