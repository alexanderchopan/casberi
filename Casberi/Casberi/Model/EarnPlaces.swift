import Foundation

/// **WHERE A PUBLIC TOKEN CAN EARN.** Make it earn's matrix: Make private's
/// own page with the question turned round. The places are the private ones
/// that pay on the token (`PrivatePlaces`, the same facts, so the two pages
/// never disagree) and the public one that lends it on its own network
/// (Aave, or Olla for AZTEC), under the same four words with Earns first.
///
/// A private place that pays nothing on the token is left out: it answers
/// Make private's question, not this one. A place whose rate is not read
/// yet stays, with a dash.
enum EarnPlaces {
    enum Place: Hashable, Sendable, Identifiable {
        case aave, olla
        case hidden(PrivatePlaces.Place)

        var id: String {
            switch self {
            case .aave: "aave"
            case .olla: "olla"
            case .hidden(let p): p.rawValue
            }
        }

        var name: String {
            switch self {
            case .aave: "Aave"
            case .olla: "Olla"
            case .hidden(let p): p.name
            }
        }

        var mark: String {
            switch self {
            case .aave: "brand-aave"
            case .olla: "brand-olla"
            case .hidden(let p): p.mark
            }
        }

        var isPublic: Bool { if case .hidden = self { false } else { true } }
    }

    /// The public place that lends the token where it is, and its rate a
    /// year once read (0.042 = 4.2%).
    struct Lends: Equatable, Sendable {
        let place: Place
        var rate: Double?
    }

    /// The places `symbol` can earn in, A–Z. `privately`: the private places
    /// that take it from here (`PrivatePlaces.takes`, or Privacy Pools alone
    /// from a network it crosses from).
    static func takes(_ symbol: String, privately: [PrivatePlaces.Place], read: PrivatePlaces.Read, lends: Lends?) -> [Place] {
        let hidden = privately.filter { PrivatePlaces.figure(nil, $0, symbol: symbol, read: read) != 0 }.map(Place.hidden)
        return (hidden + [lends?.place].compactMap { $0 })
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The number a column compares: a rate a year for Earns (nil), minutes
    /// for Ready, a share of the amount for Cost. A public place earns from
    /// the block the deposit lands in, and takes no fee of its own to enter.
    static func figure(_ q: PrivatePlaces.Question?, _ place: Place, symbol: String, read: PrivatePlaces.Read, lends: Lends?) -> Double? {
        if case .hidden(let p) = place { return PrivatePlaces.figure(q, p, symbol: symbol, read: read) }
        switch q {
        case nil: return lends?.place == place ? lends?.rate : nil
        case .soon?, .cost?: return 0
        case .hides?: return nil
        }
    }

    /// The place strictly ahead in a column, when every place in it is
    /// known: most for Earns, least for Ready and Cost. Nil for Hides, on a
    /// tie, and where nobody earns. A fact about the column, never a pick.
    static func lead(_ q: PrivatePlaces.Question?, among places: [Place], symbol: String, read: PrivatePlaces.Read, lends: Lends?) -> Place? {
        guard places.count >= 2, q != .hides else { return nil }
        let figures = places.map { figure(q, $0, symbol: symbol, read: read, lends: lends) }
        guard figures.allSatisfy({ $0 != nil }) else { return nil }
        // Rates are compared as they are printed, to a tenth of a percent:
        // 3.76% and 3.84% both read "3.8%", and neither is ahead.
        let values = figures.compactMap { $0 }.map { q == nil ? ($0 * 1000).rounded() : $0 }
        guard let top = q == nil ? values.max() : values.min(),
              values.filter({ $0 == top }).count == 1,
              let i = values.firstIndex(of: top) else { return nil }
        if q == nil, top <= 0 { return nil }
        return places[i]
    }

    /// What of the move others can still see: a public place hides nothing.
    static func hides(_ place: Place) -> String {
        if case .hidden(let p) = place { return PrivatePlaces.hides(p) }
        return String(localized: "Nothing")
    }

    static func ready(_ place: Place, symbol: String) -> String {
        if case .hidden(let p) = place { return PrivatePlaces.ready(p, symbol: symbol) }
        return String(localized: "Now")
    }

    /// The place's own fee on what you hold; nil where only its page can
    /// quote it.
    static func cost(_ place: Place, symbol: String, read: PrivatePlaces.Read, usd: Double?, crosses: Bool) -> String? {
        if case .hidden(let p) = place { return PrivatePlaces.cost(p, symbol: symbol, read: read, usd: usd, crosses: crosses) }
        return String(localized: "Free")
    }

    /// "4.2%", or nil unread.
    static func rate(_ place: Place, symbol: String, read: PrivatePlaces.Read, lends: Lends?) -> String? {
        if case .hidden(let p) = place { return PrivatePlaces.rate(p, symbol: symbol, read: read) }
        guard lends?.place == place, let r = lends?.rate else { return nil }
        return (r * 100).formatted(.number.precision(.fractionLength(0...1))) + "%"
    }
}
