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
/// the thread draws as "Not read", never a guess (prd §83).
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
        case soon, cost, limits, pays
        var id: String { rawValue }

        /// The question, as your bubble says it.
        var words: String {
            switch self {
            case .soon: String(localized: "How soon?")
            case .cost: String(localized: "What does it cost?")
            case .limits: String(localized: "Any limits?")
            case .pays: String(localized: "Who can I pay?")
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
    }

    /// The figures read live; nil is unread.
    struct Read: Equatable, Sendable {
        /// Privacy Pools' rate on this token, after its fee (0.0203 = 2.0%).
        var poolsRate: Double?
        /// Privacy Pools' vetting fee on a deposit, basis points.
        var poolsVettingBps: Int?
        /// "$11 or 0.005 ETH".
        var poolsLeast: String?
        /// What private TAC earned, a fraction a year.
        var tacitRate: Double?
    }

    static let poolsTokens: Set<String> = ["ETH", "USDC", "USDT"]
    static let aztecTokens: Set<String> = ["ETH", "USDC", "WETH"]
    /// Starfish's own list (`TacitStarfish.assets`); wstETH is Earn's.
    static let starfishTokens: Set<String> = ["ETH", "TAC", "DAI"]

    /// The places that take `symbol` from your public account on Ethereum,
    /// A–Z. Railgun takes any Ethereum token.
    static func takes(_ symbol: String, open: Open) -> [Place] {
        let s = symbol.uppercased()
        var out: [Place] = []
        if open.aztec, aztecTokens.contains(s) { out.append(.aztec) }
        if open.pools, poolsTokens.contains(s) { out.append(.pools) }
        if open.railgun { out.append(.railgun) }
        if open.tacit, starfishTokens.contains(s) { out.append(.starfish) }
        if open.tacit, s == "TAC" { out.append(.tacit) }
        return out
    }

    /// "2.0%".
    static func percent(_ r: Double) -> String {
        (r * 100).formatted(.number.precision(.fractionLength(1))) + "%"
    }

    /// What it earns once in, the thread's first answer; nil unread.
    static func earns(_ place: Place, symbol: String, read: Read) -> String? {
        switch place {
        case .aztec, .railgun: return String(localized: "Nothing")
        case .pools: return read.poolsRate.map { String(localized: "\(percent($0)) in Aave") }
        // Starfish publishes no rate for what it holds (TacitStarfish).
        case .starfish: return String(localized: "No rate published")
        case .tacit:
            return read.tacitRate.map { String(localized: "\(percent($0)) of Tacit's fees") }
                ?? String(localized: "A share of Tacit's fees")
        }
    }

    /// One place's answer to one question; nil unread.
    static func answer(_ q: Question, _ place: Place, symbol: String, read: Read) -> String? {
        switch (q, place) {
        case (.soon, .aztec): return String(localized: "5 to 15 minutes")
        case (.soon, .pools): return String(localized: "15 min to hours")
        case (.soon, .railgun): return String(localized: "About an hour")
        case (.soon, .starfish): return String(localized: "About 5 minutes")
        case (.soon, .tacit): return String(localized: "About a minute")

        case (.cost, .aztec): return String(localized: "0.5%")
        case (.cost, .pools):
            return read.poolsVettingBps.map { bps in
                bps == 0 ? String(localized: "Nothing to move in")
                    : percent(Double(bps) / 10_000)
            }
        case (.cost, .railgun): return String(localized: "0.25%")
        // Both quote their fee on their page, from the pool's own figures.
        case (.cost, .starfish), (.cost, .tacit): return String(localized: "Quoted first")

        case (.limits, .aztec): return String(localized: "$100 a day, more with a co-signer")
        case (.limits, .pools): return read.poolsLeast.map { String(localized: "At least \($0)") }
        case (.limits, .railgun): return String(localized: "None")
        case (.limits, .starfish): return String(localized: "Only while its pool has room")
        case (.limits, .tacit): return String(localized: "None")

        case (.pays, .aztec): return String(localized: "Aztec accounts, or any Ethereum address")
        case (.pays, .pools): return String(localized: "Anyone, through a relayer")
        case (.pays, .railgun): return String(localized: "Anyone on Ethereum")
        case (.pays, .starfish): return String(localized: "Starfish accounts, or back to your account")
        case (.pays, .tacit): return String(localized: "Tacit accounts, or any Ethereum address")
        }
    }

    /// Casberi's line over the places' answers to `q`.
    static func lead(_ q: Question?, symbol: String, count: Int) -> String {
        switch q {
        case nil:
            return count == 1 ? String(localized: "One place takes \(symbol). What it earns:")
                : String(localized: "\(count) places take \(symbol). What each earns:")
        case .soon?: return String(localized: "Private after:")
        case .cost?: return String(localized: "To move in:")
        case .limits?: return String(localized: "Limits:")
        case .pays?: return String(localized: "From there, you can pay:")
        }
    }
}
