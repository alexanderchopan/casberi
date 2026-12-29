import Foundation

/// **A PAYMENT, ROUTED.** Money that arrives in public is waiting for
/// somewhere to go. A plan says how much of one token each private place
/// gets, and what stays in public. It never moves anything: each place's own
/// page still sends its part, with its own checks and its own hold, so a plan
/// that is wrong can only ever prefill a figure the page then judges.
///
/// Amounts are whole tokens, cut down (never rounded up) to the token's
/// decimals, so the parts can never add up to more than there is.
struct RoutePlan: Equatable {
    typealias Place = PrivatePlaces.Place

    /// The token it splits, by Make private's id for it.
    let token: String
    /// How much of it there was when the plan was begun.
    let whole: Double
    /// How many decimals a figure keeps: the token's, and never more than six.
    let decimals: Int
    /// What each place gets.
    private(set) var gets: [Place: Double] = [:]
    /// The key that set each part: the one lit while its place is in hand.
    /// Kept, not worked back from the figure, which another place's part
    /// would change the reading of.
    private(set) var keys: [Place: Double] = [:]
    /// The places whose part has gone: their figures no longer change.
    private(set) var sent: Set<Place> = []

    init(token: String, whole: Double, decimals: Int) {
        self.token = token
        self.decimals = max(0, min(decimals, 6))
        self.whole = Self.cut(max(0, whole), self.decimals)
    }

    var given: Double { gets.values.reduce(0, +) }

    /// What no place gets: it stays in public.
    var stays: Double { Self.cut(max(0, whole - given), decimals) }

    /// A share for a place: 25% or 50% of the whole, as on every amount
    /// page, or all that is still free. Never more than is free (its own
    /// part counts as free), so nothing is taken from another place.
    mutating func give(_ place: Place, part: Double) {
        guard !sent.contains(place), part > 0 else { return }
        let free = Self.cut(stays + (gets[place] ?? 0), decimals)
        let amount = part >= 1 ? free : min(Self.cut(whole * part, decimals), free)
        gets[place] = amount > 0 ? amount : nil
        keys[place] = amount > 0 ? part : nil
    }

    /// Whether that key set the place's part, which lights it.
    func holds(_ place: Place, part: Double) -> Bool {
        !sent.contains(place) && gets[place] != nil && keys[place] == part
    }

    mutating func clear(_ place: Place) {
        guard !sent.contains(place) else { return }
        gets[place] = nil
        keys[place] = nil
    }

    /// The next place to send to, in the order the page lists them.
    func next(in order: [Place]) -> Place? {
        order.first { gets[$0] != nil && !sent.contains($0) }
    }

    mutating func markSent(_ place: Place) {
        if gets[place] != nil { sent.insert(place) }
    }

    /// A send that moved nothing: the place is to do again.
    mutating func unsend(_ place: Place) { sent.remove(place) }

    /// Something is planned and not yet sent.
    var pending: Bool { gets.keys.contains { !sent.contains($0) } }

    /// Every place that gets something has been sent to.
    var done: Bool { !gets.isEmpty && !pending }

    /// The figure a place's page opens with: its part, and never more than
    /// is held now (a balance can fall after the plan is made). Nil where
    /// nothing is left to send there.
    func fill(_ place: Place, held: Double) -> String? {
        guard let own = gets[place], !sent.contains(place) else { return nil }
        let amount = Self.cut(min(own, max(0, held)), decimals)
        return amount > 0 ? Self.plain(amount, decimals) : nil
    }

    /// Cut down to so many decimals. The nudge keeps 0.3 from printing as
    /// 0.299999 where binary could not hold it.
    static func cut(_ n: Double, _ places: Int) -> Double {
        let scale = pow(10, Double(places))
        return ((n * scale) + 1e-7).rounded(.down) / scale
    }

    /// "100", "0.05": digits and a point, as an amount field takes them.
    static func plain(_ n: Double, _ places: Int) -> String {
        var s = String(format: "%.\(max(0, min(places, 6)))f", locale: Locale(identifier: "en_US_POSIX"), n)
        while s.contains("."), s.hasSuffix("0") || s.hasSuffix(".") { s.removeLast() }
        return s
    }
}
