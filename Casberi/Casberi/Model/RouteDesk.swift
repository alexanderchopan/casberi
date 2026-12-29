import Foundation
import Observation

/// The plan in hand while a payment is routed (`RoutePlan`), kept across the
/// pages it opens: a place's page takes the thread's place, and the plan has
/// to be there when the thread comes back. In memory only: a plan is minutes
/// old or it is nothing.
@MainActor @Observable final class RouteDesk {
    static let shared = RouteDesk()

    private(set) var plan: RoutePlan?
    /// The place whose part the keys set.
    var picked: RoutePlan.Place?
    /// The place whose page a route opened last: when, what was held then,
    /// and its part. A send that begins there after that is its part going,
    /// and so is the holding falling by it. `runs` goes false once the
    /// thread is back with nothing sent: after that only the holding says.
    @ObservationIgnored private var opened: (place: RoutePlan.Place, at: Date, held: Double, part: Double, runs: Bool)?
    /// Each sent place's run, so one that moved nothing is to do again.
    @ObservationIgnored private var runs: [RoutePlan.Place: Date] = [:]
    /// Read once by the page it was meant for, then gone.
    @ObservationIgnored private var fill: (place: RoutePlan.Place, symbol: String, amount: String, at: Date)?

    /// The plan for a token as it stands now. A plan made for another token,
    /// or one made before more arrived, starts again.
    func current(token: String, whole: Double, decimals: Int) -> RoutePlan {
        if let plan, plan.token == token, whole <= plan.whole * 1.000001 { return plan }
        return RoutePlan(token: token, whole: whole, decimals: decimals)
    }

    /// A plan is under way: a part has gone and a part is still to send.
    /// One only drawn up, with nothing sent, is not: it may have been left.
    var underway: Bool { plan.map { $0.pending && !$0.sent.isEmpty } ?? false }

    func give(_ place: RoutePlan.Place, part: Double, in now: RoutePlan) {
        var next = now
        next.give(place, part: part)
        plan = next
    }

    func clear(_ place: RoutePlan.Place, in now: RoutePlan) {
        var next = now
        next.clear(place)
        plan = next
    }

    /// A place's page is about to open with its part filled in.
    func go(_ place: RoutePlan.Place, amount: String, symbol: String, held: Double, in now: RoutePlan) {
        plan = now
        picked = nil
        opened = (place, .now, held, Double(amount) ?? 0, true)
        fill = (place, symbol, amount, .now)
    }

    /// The figure for the page that just opened, once, and only onto the
    /// token it was counted in: a page that came up on another token (it
    /// does not hold the one routed) stays empty, never 30 of something
    /// else. One left unread (the page never came up) is not handed to a
    /// page opened by hand later.
    func take(_ place: RoutePlan.Place, symbol: String) -> String? {
        guard let f = fill, f.place == place else { return nil }
        fill = nil
        // A page that did not take the part is not the route's page: a
        // send from it is never counted as the part going.
        guard f.symbol.caseInsensitiveCompare(symbol) == .orderedSame,
              Date.now.timeIntervalSince(f.at) < 60 else { opened = nil; return nil }
        return f.amount
    }

    /// What has happened since says about the plan, asked when the thread
    /// comes back (`back`), when a send begins or ends over it and when the
    /// holding changes. A send begun on the page a route opened is that
    /// place's part; so is the holding falling by the part, which is all a
    /// place whose move keeps no steps (Starfish) has to say it. A send
    /// that ended having moved nothing puts the part back. Once the thread
    /// is back with nothing sent, a later send is never taken for the part:
    /// it may be from somewhere else.
    func settle(held: Double, back: Bool = false) {
        let run = PrivateSendSteps.shared.run
        if var o = opened {
            if o.runs, let run, run.started >= o.at, Self.moves(run.from, into: o.place, token: plan?.token ?? "") {
                plan?.markSent(o.place)
                runs[o.place] = run.started
                opened = nil
            } else if o.part > 0, o.held - held >= o.part * 0.9, Date.now.timeIntervalSince(o.at) < 1800 {
                plan?.markSent(o.place)
                opened = nil
            } else if back {
                o.runs = false
                opened = o
            }
        }
        if let run, run.ended != nil, run.ok == false, !run.reachedNetwork,
           let place = runs.first(where: { $0.value == run.started })?.key {
            plan?.unsend(place)
            runs[place] = nil
        }
    }

    /// Whether a send is a move into that place, as far as it has said
    /// whose it is. Starfish's move in keeps no steps, so no send is its.
    /// ETH goes into Tacit by Send, to its pool, so Send's own run is its.
    private static func moves(_ from: PrivateSendSteps.Source?, into place: RoutePlan.Place, token: String) -> Bool {
        switch place {
        case .aztec: from == nil || from == .aztec
        case .railgun: from == nil || from == .railgun
        case .pools: from == nil || from == .privacyPools
        case .tacit: from == nil || from == .tacitIn || (from == .move && token.uppercased() == "ETH")
        case .starfish: false
        }
    }

    /// The thread has gone: a plan with nothing left to send is over.
    func leave() {
        picked = nil
        if plan?.pending != true {
            plan = nil
            runs = [:]
        }
    }
}
