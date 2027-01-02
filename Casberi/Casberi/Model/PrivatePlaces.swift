import Foundation

/// **MAKE SOMETHING PRIVATE, AS A THREAD (owner, 2026-12-17: "how would they
/// know which earns more or that privacy pools earns on aave"; spec
/// `docs/specs/make-private-chat-spec.md`).** What each private place says
/// about moving a public Ethereum token IN: which take it, and one figure per
/// question, so a thread can answer a question with the places side by side.
///
/// These are the move-in facts, not Receive's: Receive says what being PAID
/// there is like (Aztec's 20 seconds is a send between Aztec accounts; moving
/// in goes through Shield, 5 to 15 minutes). The words match each place's own
/// page, which says the exact figure before the hold.
///
/// Nothing here ranks: places are A–Z, and a figure not read is nil, which
/// is drawn as a dash or "Couldn't check", never a guess.
enum PrivatePlaces {
    enum Place: String, CaseIterable, Sendable, Identifiable {
        case aztec, pools, railgun, starfish, tacit
        var id: String { rawValue }

        var name: String {
            switch self {
            case .aztec: "Aztec"
            case .pools: "Privacy Pools"
            case .railgun: "Railgun"
            case .starfish: "Starfish"
            case .tacit: "Tacit"
            }
        }

        /// Its mark, as Receive draws it.
        var mark: String {
            switch self {
            case .aztec: "brand-aztec"
            case .pools: "brand-privacy-pools"
            case .railgun: "brand-railgun"
            case .starfish, .tacit: "brand-tacit"
            }
        }
    }

    /// What you can ask once the places have answered what they earn.
    enum Question: String, CaseIterable, Sendable, Identifiable {
        case hides, soon, cost
        var id: String { rawValue }

        /// Its word, the same over Make private's matrix and on Send's
        /// choices, in the order both stand: Hides, Ready, Cost, then Earns.
        var words: String {
            switch self {
            case .hides: String(localized: "Hides")
            case .soon: String(localized: "Ready")
            case .cost: String(localized: "Cost")
            }
        }
        /// The last word, whose question is nil.
        static var earns: String { String(localized: "Earns") }
    }

    /// Which places this phone can move into today.
    struct Open: Equatable, Sendable {
        var aztec = false
        var pools = false
        var railgun = false
        /// A Tacit account is open here (Tacit and Starfish).
        var tacit = false
        /// **TACIT TAKES ETH TOO (owner, 2026-12-18: "it's not offering
        /// Tacit").** Tacit (V1)'s pool has a deposit address on Ethereum:
        /// ETH sent to it moves into the pool. True when that address is
        /// Ethereum's.
        var tacitETH = false
        /// Tacit's first pool takes new money (`TacitFirstPool`). Starfish,
        /// its second chain, is apart from this.
        var firstPool = true
        /// A Tacit account was read but this account has no co-signer to
        /// open it: the thread says so instead of leaving Tacit out unsaid.
        var tacitNeedsCoSigner = false
    }

    /// The figures read live; nil is unread.
    struct Read: Equatable, Sendable {
        /// Privacy Pools' rate on this token, after its fee (0.0203 = 2.0%).
        var poolsRate: Double?
        /// Privacy Pools' vetting fee on a deposit, basis points.
        var poolsVettingBps: Int?
        /// What private TAC earned, a fraction a year.
        var tacitRate: Double?
        /// Starfish's rate on this token, measured from its share's worth
        /// (`TacitStarfish.rate`); nil under a day of marks.
        var starfishRate: Double? = nil
        /// Starfish's fee to move in, as a share of what you hold: it is one
        /// amount whatever you move, so it weighs more on less.
        var starfishFeeShare: Double? = nil
    }

    static let poolsTokens: Set<String> = ["ETH", "USDC", "USDT"]
    static let aztecTokens: Set<String> = ["ETH", "USDC", "WETH"]
    /// Starfish's own list (`TacitStarfish.assets`); wstETH is Earn's.
    static let starfishTokens: Set<String> = ["ETH", "TAC", "DAI", "USDC", "USDT", "USDS", "USDE", "BOLD"]
    /// The dollars Starfish takes and holds as DAI (`StarfishStables`).
    static let becomeDAI: Set<String> = ["USDC", "USDT", "USDS", "USDE", "BOLD"]

    /// The places that take `symbol` from your public account on Ethereum,
    /// A–Z. Railgun takes any Ethereum token.
    static func takes(_ symbol: String, open: Open) -> [Place] {
        let s = symbol.uppercased()
        var out: [Place] = []
        if open.aztec, aztecTokens.contains(s) { out.append(.aztec) }
        if open.pools, poolsTokens.contains(s) { out.append(.pools) }
        if open.railgun { out.append(.railgun) }
        if open.tacit, starfishTokens.contains(s) { out.append(.starfish) }
        if open.tacit, open.firstPool, s == "TAC" || (s == "ETH" && open.tacitETH) { out.append(.tacit) }
        return out
    }

    /// "2.0%".
    static func percent(_ r: Double) -> String {
        (r * 100).formatted(.number.precision(.fractionLength(1))) + "%"
    }

    /// What it earns once in, the first line on each card; nil unread.
    /// **EACH SAYS "EARNS" (owner, 2026-12-17):** a bare "Nothing" under a
    /// place read as nothing of yours being there.
    static func earns(_ place: Place, symbol: String, read: Read) -> String? {
        switch place {
        case .aztec, .railgun: return String(localized: "Earns nothing")
        case .pools: return read.poolsRate.map { String(localized: "Earns \(percent($0)) in Aave") }
        // Starfish publishes no rate for what it holds (TacitStarfish).
        case .starfish where becomeDAI.contains(symbol.uppercased()):
            return read.starfishRate.map { String(localized: "Earns about \(percent($0)), as DAI") }
                ?? String(localized: "Earns a variable amount, as DAI")
        case .starfish:
            return read.starfishRate.map { String(localized: "Earns about \(percent($0))") }
                ?? String(localized: "Earns a variable amount")
        // ETH in Tacit's pool is hidden, not lent: the fees are the TAC chain's.
        case .tacit where symbol.uppercased() == "ETH":
            return String(localized: "Earns nothing")
        case .tacit:
            return read.tacitRate.map { String(localized: "Earns \(percent($0)) of Tacit's fees") }
                ?? String(localized: "Earns a share of Tacit's fees")
        }
    }

    /// **THE BEST FOR WHAT YOU ASKED (owner, 2026-12-18: "do all").** The
    /// one place among `places` that is strictly best on the question, and
    /// the word its card wears ("Earns most", "Fastest", "Cheapest"); nil
    /// when any of them is unread or quoted later (a stamp over an unknown
    /// would be a guess), when two tie, when nobody earns, and for Hides,
    /// which has no better. A fact about the choice you
    /// tapped, never a pick: the cards stay A–Z and nothing is chosen.
    static func best(_ q: Question?, among places: [Place], symbol: String, read: Read) -> (place: Place, word: String)? {
        guard places.count >= 2 else { return nil }
        let figures = places.map { figure(q, $0, symbol: symbol, read: read) }
        guard figures.allSatisfy({ $0 != nil }) else { return nil }
        let values = figures.compactMap { $0 }
        let higher = q == nil
        guard let top = higher ? values.max() : values.min(),
              values.filter({ $0 == top }).count == 1,
              let i = values.firstIndex(of: top) else { return nil }
        if higher && top <= 0 { return nil }
        let word: String
        switch q {
        case nil: word = String(localized: "Earns most")
        case .soon?: word = String(localized: "Fastest")
        case .cost?: word = String(localized: "Cheapest")
        default: return nil
        }
        return (places[i], word)
    }

    /// The number `best` compares: a rate a year for Earns, minutes for Ready
    /// (a range's middle), a fraction of the amount for Cost.
    static func figure(_ q: Question?, _ place: Place, symbol: String, read: Read) -> Double? {
        let eth = symbol.uppercased() == "ETH"
        switch q {
        case nil:
            switch place {
            case .aztec, .railgun: return 0
            case .pools: return read.poolsRate
            case .starfish: return read.starfishRate
            case .tacit: return eth ? 0 : read.tacitRate
            }
        case .soon?:
            switch place {
            case .aztec: return 10
            case .pools: return 120
            case .railgun: return 60
            case .starfish: return 5
            // ETH's "a few minutes" is no figure: level with Starfish's
            // five, so neither is called the fastest.
            case .tacit: return eth ? 5 : 1
            }
        case .cost?:
            switch place {
            case .aztec: return 0.005
            case .pools: return read.poolsVettingBps.map { Double($0) / 10_000 }
            case .railgun: return 0.0025
            case .starfish: return read.starfishFeeShare
            case .tacit: return eth ? 0 : nil
            }
        default: return nil
        }
    }

    /// One place's answer to one question; nil unread.
    static func answer(_ q: Question, _ place: Place, symbol: String, read: Read) -> String? {
        switch (q, place) {
        // A whole line under a place's name: a bare "Both" there asks both what.
        case (.hides, .aztec), (.hides, .railgun), (.hides, .starfish): return String(localized: "Hides sender and receiver")
        case (.hides, .pools), (.hides, .tacit): return String(localized: "Hides the sender")

        case (.soon, .aztec): return String(localized: "5 to 15 minutes")
        case (.soon, .pools): return String(localized: "15 minutes to a few hours")
        case (.soon, .railgun): return String(localized: "About an hour")
        case (.soon, .starfish): return String(localized: "About 5 minutes")
        case (.soon, .tacit):
            // ETH is paid to the pool's address and moved in after (Receive's words).
            return symbol.uppercased() == "ETH" ? String(localized: "In a few minutes") : String(localized: "About a minute")

        case (.cost, .aztec): return String(localized: "0.5%")
        case (.cost, .pools):
            return read.poolsVettingBps.map { bps in
                bps == 0 ? String(localized: "Free to move in")
                    : percent(Double(bps) / 10_000)
            }
        case (.cost, .railgun): return String(localized: "0.25%")
        // Both quote their fee on their page, from the pool's own figures.
        // ETH into Tacit is a send to its pool's address: its network fee.
        case (.cost, .tacit) where symbol.uppercased() == "ETH": return String(localized: "Just the network fee")
        case (.cost, .starfish), (.cost, .tacit): return String(localized: "Shown before you send")
        }
    }

    // MARK: - The matrix

    /// **ONE FIGURE A CELL.** Make private stands the places side by side
    /// under Hides, Ready, Cost and Earns, so each fact here is a word or a
    /// number. Nil is not known, which the matrix draws as a dash and says
    /// aloud in full.
    ///
    /// Who a payment from there keeps hidden. "Both" holds between two people
    /// on the same place: paying an ordinary Ethereum address shows who got
    /// it, which the payment itself says. A send on Starfish publishes notes
    /// and spent marks, no address of either side (its blocks, as the bundled
    /// wallet checks them).
    static func hides(_ place: Place) -> String {
        switch place {
        case .aztec, .railgun, .starfish: return String(localized: "Both")
        case .pools, .tacit: return String(localized: "Sender")
        }
    }

    /// `answer(.soon)`, short: a range says its far end.
    static func ready(_ place: Place, symbol: String) -> String {
        switch place {
        case .aztec: return String(localized: "\(15) min")
        case .pools: return String(localized: "Hours")
        case .railgun: return String(localized: "1 hour")
        case .starfish: return String(localized: "\(5) min")
        case .tacit: return symbol.uppercased() == "ETH" ? String(localized: "Minutes") : String(localized: "\(1) min")
        }
    }

    /// How long until money sent there is private, as its card says it while
    /// it waits: what is left of what the place usually takes, never a count
    /// below nothing. `waited`: seconds since the network had it.
    static func wait(_ place: Place, symbol: String, waited: Double) -> String {
        let usual: Double? = switch place {
        case .aztec: 15
        case .pools: nil
        case .railgun: 60
        case .starfish: 5
        case .tacit: symbol.uppercased() == "ETH" ? 5 : 1
        }
        guard let usual else { return String(localized: "Private in a few hours") }
        let left = Int((usual - max(0, waited) / 60).rounded(.up))
        return left < 1 ? String(localized: "Private any minute now") : String(localized: "Private in about \(left) min")
    }

    /// The place's own fee on what you hold, in money where it has a price.
    /// `crosses`: it comes from another network, whose crossing takes a fee
    /// only its page can quote, so no figure here is the cost.
    static func cost(_ place: Place, symbol: String, read: Read, usd: Double?, crosses: Bool = false) -> String? {
        guard !crosses, let share = figure(.cost, place, symbol: symbol, read: read) else { return nil }
        if share == 0 { return String(localized: "Free") }
        guard let usd else { return (share * 100).formatted(.number.precision(.fractionLength(0...2))) + "%" }
        let cents = (usd * share * 100).rounded()
        if cents < 1 { return "<1¢" }
        if cents < 100 { return "\(Int(cents))¢" }
        return (cents / 100).formatted(.currency(code: "USD").precision(.fractionLength(cents < 1000 ? 2 : 0)))
    }

    /// "2%", "3.8%", "0%". Starfish and Tacit earn by what others pay and
    /// publish no rate: until one is measured it "Varies", as Privacy Pools'
    /// does while no token is asked, since each has its own. Nil unread.
    static func rate(_ place: Place, symbol: String, read: Read) -> String? {
        if let r = figure(nil, place, symbol: symbol, read: read) {
            return (r * 100).formatted(.number.precision(.fractionLength(0...1))) + "%"
        }
        return place == .starfish || place == .tacit || (place == .pools && symbol.isEmpty) ? String(localized: "Varies") : nil
    }
}
