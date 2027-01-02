import Foundation

/// **WHAT EARN'S TABLE DOES WITH A ROW.** The rules that decide which rows
/// stand, which dim, and where a tap on one leads, kept apart from the page
/// so they can be driven without it (`scripts/earn-rows-selftest.sh`). A row
/// that led to the wrong side of a move, or a dimmed row that still took a
/// tap, would send money somewhere the page did not say.
enum EarnRows {
    /// The key held down on the page; nil at rest.
    enum Ask { case deposit, withdraw }
    /// Where a tap on a row leads.
    enum Door: Equatable { case put, take, none }

    /// At rest a row with money in it opens its Withdraw and one with none
    /// its Deposit. A key held down decides for every row, and Withdraw
    /// opens nothing where there is nothing to take out.
    static func door(held: Bool, asks: Ask?) -> Door {
        switch asks {
        case .deposit: .put
        case .withdraw: held ? .take : .none
        case nil: held ? .take : .put
        }
    }

    /// What Back undoes on the page: the last thing done, a side opened or a
    /// key put down, and then the page itself.
    enum Back: Equatable { case shut, letGo, leave }

    static func back(open: Bool, asks: Bool, askedInside: Bool) -> Back {
        if open, !(asks && askedInside) { return .shut }
        return asks ? .letGo : .leave
    }

    /// Withdrawing, what you have nothing in dims. Otherwise, held for a
    /// token on Home, what cannot take that token does.
    static func dims(held: Bool, name: String, asks: Ask?, wanted: String?) -> Bool {
        if asks == .withdraw { return !held }
        guard let wanted else { return false }
        return !takes(name, wanted)
    }

    /// A row takes a token when it is that token, or a pool with it as one
    /// side (Tacit's pools call their ETH "cETH").
    static func takes(_ name: String, _ token: String) -> Bool {
        let want = token.uppercased()
        return name.split(separator: "/").contains { $0.uppercased() == want || $0.uppercased() == "C" + want }
    }

    /// What You have says, in dollars: nothing is said to be nothing only
    /// where it was read. Nil is not known, which the table draws as a dash.
    static func have(held: Bool, read: Bool, usd: Double?) -> Double? {
        held ? usd : read ? 0 : nil
    }

    /// What you have leads its place, most first; the rest keep their order.
    static func leads(_ a: (held: Bool, worth: Double), _ b: (held: Bool, worth: Double)) -> Bool {
        a.held != b.held ? a.held : a.worth > b.worth
    }

    /// A side with no more rows than this fits the page, and folds nothing.
    static let fits = 8

    /// How many of a place's rows stand before "N more", given which of them
    /// you have money in (held first, as `leads` orders them): your biggest
    /// three, or the place's first row where you have none. One row left over
    /// is simply shown, since "1 more" would cost the same line.
    static func fold(held: [Bool], whole: Bool) -> (shown: Int, more: Int) {
        guard !whole else { return (held.count, 0) }
        let mine = held.filter { $0 }.count
        let lead = mine == 0 ? min(1, held.count) : min(3, mine)
        let rest = held.count - lead
        return rest > 1 ? (lead, rest) : (held.count, 0)
    }

    /// Points a dollar a day: what the place says a day brings over what is
    /// held there, and the plain rate of one where either is unread.
    static func pointsADollar(perDay: Double, usd: Double) -> Int {
        guard perDay > 0, usd > 0, (perDay / usd).isFinite else { return 1 }
        return max(1, Int((perDay / usd).rounded()))
    }
}
