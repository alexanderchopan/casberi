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
        /// What one unit of gas on Ethereum costs now, in dollars.
        var gasUSD: Double? = nil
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

    /// Whether this phone can move anything into `place` at all.
    static func offers(_ place: Place, open: Open) -> Bool {
        switch place {
        case .aztec: open.aztec
        case .pools: open.pools
        case .railgun: open.railgun
        case .starfish: open.tacit
        case .tacit: open.tacit && open.firstPool
        }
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

    /// What a place earns a year; nil unread, or never published.
    static func yearly(_ place: Place, symbol: String, read: Read) -> Double? {
        switch place {
        case .aztec, .railgun: 0
        case .pools: read.poolsRate
        case .starfish: read.starfishRate
        case .tacit: symbol.uppercased() == "ETH" ? 0 : read.tacitRate
        }
    }

    /// Its own fee as a share of what goes in; nil unread, or where its page
    /// quotes it.
    static func share(_ place: Place, symbol: String, read: Read) -> Double? {
        switch place {
        case .aztec: 0.005
        case .pools: read.poolsVettingBps.map { Double($0) / 10_000 }
        case .railgun: 0.0025
        case .starfish: read.starfishFeeShare
        case .tacit: symbol.uppercased() == "ETH" ? 0 : nil
        }
    }

    /// **WHAT THE NETWORK TAKES, IN GAS.** Your account pays it on every move
    /// in, so a place whose own fee is nothing is not free: on a small amount
    /// it is most of the cost. Measured on Ethereum and rounded up, with your
    /// account's own overhead and an approval where the token needs one.
    /// Starfish's other dollars are swapped for DAI on the way.
    static func gas(_ place: Place, symbol: String) -> Int {
        let s = symbol.uppercased()
        switch place {
        case .aztec: return 350_000
        case .pools: return s == "ETH" ? 1_050_000 : 1_100_000
        case .railgun: return 800_000
        case .starfish where becomeDAI.contains(s): return 450_000
        case .starfish: return s == "ETH" ? 210_000 : 280_000
        case .tacit: return s == "ETH" ? 140_000 : 280_000
        }
    }

    // MARK: - Said aloud, where the card shows a mark or a figure

    /// Who a payment from there hides.
    static func hides(_ place: Place) -> String {
        switch place {
        case .aztec, .railgun, .starfish: String(localized: "Hides sender and receiver")
        case .pools, .tacit: String(localized: "Hides the sender")
        }
    }

    /// How long a move in takes, in full.
    static func takesTime(_ place: Place, symbol: String) -> String {
        switch place {
        case .aztec: String(localized: "5 to 15 minutes")
        case .pools: String(localized: "15 minutes to a few hours")
        case .railgun: String(localized: "About an hour")
        case .starfish: String(localized: "About 5 minutes")
        // ETH is paid to the pool's address and moved in after (Receive's words).
        case .tacit: symbol.uppercased() == "ETH" ? String(localized: "In a few minutes") : String(localized: "About a minute")
        }
    }

    /// A dash under Cost where the fee is the page's own to quote, from the
    /// pool's figures: nil where it is only not read yet.
    static func quotes(_ place: Place, symbol: String, read: Read) -> String? {
        guard place == .starfish || place == .tacit, share(place, symbol: symbol, read: read) == nil else { return nil }
        return String(localized: "Shown before you send")
    }

    // MARK: - The matrix

    /// **ONE FIGURE A CELL.** The table stands the places side by side under
    /// Cost, Earns and Ready, so each fact here is a number. Nil is not known,
    /// which the table draws as a dash and says aloud in full.
    ///
    /// `takesTime`, short: a range says its far end, and Privacy Pools',
    /// which has none, that it is an hour or more.
    static func ready(_ place: Place, symbol: String) -> String {
        switch place {
        case .aztec: return String(localized: "\(15)m")
        case .pools: return String(localized: "\(1)h+")
        case .railgun: return String(localized: "\(1)h")
        case .starfish: return String(localized: "\(5)m")
        case .tacit: return symbol.uppercased() == "ETH" ? String(localized: "\(5)m") : String(localized: "\(1)m")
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

    /// What the move takes in all: the place's own fee on what you hold, and
    /// the network's. In money where the token has a price; with none, the
    /// place's share and a plus for the network's.
    /// `crosses`: it comes from another network, whose crossing takes a fee
    /// only its page can quote, so no figure here is the cost.
    static func cost(_ place: Place, symbol: String, read: Read, usd: Double?, crosses: Bool = false) -> String? {
        guard !crosses, let share = share(place, symbol: symbol, read: read) else { return nil }
        if usd == nil, share > 0 {
            return (share * 100).formatted(.number.precision(.fractionLength(0...2))) + "%+"
        }
        guard let network = read.gasUSD.map({ $0 * Double(gas(place, symbol: symbol)) }) else { return nil }
        let cents = (((usd ?? 0) * share + network) * 100).rounded(.toNearestOrEven)
        if cents < 1 { return "<1¢" }
        if cents < 100 { return "\(Int(cents))¢" }
        return (cents / 100).formatted(.currency(code: "USD").precision(.fractionLength(cents < 1000 ? 2 : 0)))
    }

    /// "2%", "3.8%", "0%". Starfish and Tacit earn by what others pay and
    /// publish no rate: until one is measured it "Varies", as Privacy Pools'
    /// does while no token is asked, since each has its own. Nil unread.
    static func rate(_ place: Place, symbol: String, read: Read) -> String? {
        if let r = yearly(place, symbol: symbol, read: read) {
            return (r * 100).formatted(.number.precision(.fractionLength(0...1))) + "%"
        }
        return place == .starfish || place == .tacit || (place == .pools && symbol.isEmpty) ? String(localized: "Varies") : nil
    }
}
