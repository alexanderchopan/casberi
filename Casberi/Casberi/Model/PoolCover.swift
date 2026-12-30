import Foundation

/// **HOW HIDDEN A PRIVACY POOLS MOVE IS, COUNTED ON THE PHONE (2026-12-17).**
/// Every deposit into 0xBow's v2 yield pools on Ethereum is public: who made
/// it, how much went in and when (each PPRouter's `Deposited` log). From that
/// list alone, and never by asking 0xBow (which would learn which pool you
/// look at, as Ambire's reference app also declines to do):
///
/// - **Cover:** other people's deposits of at least what you send, in the
///   last 90 days. A send of that much could have come from any of them.
///   Your own deposits never count: they hide nothing.
/// - **Leaks,** worst first, each said where you send with its fix when one
///   amount would mend it:
///   1. `uniqueAmount`: you deposited about what you send, and nobody else
///      did. Anyone can match the two. Fix: a common amount under it.
///   2. `toDepositor`: part of it goes back to the address that deposited,
///      which ties the rest to it. Fix: send all of it, unless some of what
///      that would send is the rest of a deposit already sent from.
///   3. `restToDepositor`: it goes back to that address out of a deposit you
///      already sent from, which ties those sends to you. No amount mends it.
///   4. `addsUp`: it takes the last of a deposit you already sent from, so
///      the sends add up to it. No amount mends it either: less only leaves
///      a rest that does the same later.
///   5. `fresh`: your newest deposit is under a day old.
///   6. `thin`: fewer than `reassuring` deposits cover the send.
/// - **Moving in,** `unusualDeposit`: nobody else deposited about this much,
///   so sending all of it later is easy to tie back. Fix: a common amount.
/// - **Common amounts:** the round figures at least `reassuring` other
///   people put in over the window, which Move in offers first.
///
/// Amounts are compared within a band, not exactly: a v2 deposit becomes
/// yield shares, so what comes out is what went in plus Aave's interest less
/// the relayer's fee (measured 2026-12-17: "100 USDC" deposits read
/// 100.000005 to 100.000014; ETH ones 0.009998 for 0.01).
enum PoolCover {
    struct Deposit: Codable, Equatable {
        /// "ETH", "USDC", "USDT": what went in, never the share.
        let symbol: String
        /// In the token, human units.
        let amount: Double
        let time: Date
        /// Lowercased.
        let depositor: String
        /// Lowercased transaction hash.
        let tx: String
        /// `tx:logIndex`, unique per log.
        let id: String
    }

    static let window: TimeInterval = 90 * 24 * 60 * 60
    /// Fewer deposits than this covering a send is said in amber.
    static let reassuring = 5
    /// A deposit younger than this is easy to tie to a send from it.
    static let settleTime: TimeInterval = 24 * 60 * 60
    /// Two amounts within this share of each other read as the same to anyone
    /// matching a send to a deposit: interest and the fee move a figure about
    /// 1% over months.
    static let matchBand = 0.03
    /// A round figure counts a deposit as its own within this share.
    static let roundBand = 0.01

    /// The round figures Move in may offer, by token.
    static let rounds: [String: [Double]] = [
        "ETH": [0.005, 0.01, 0.02, 0.05, 0.1, 0.2, 0.5, 1, 2, 5, 10],
        "USDC": [10, 20, 50, 100, 200, 500, 1000, 2000, 5000, 10000],
        "USDT": [10, 20, 50, 100, 200, 500, 1000, 2000, 5000, 10000],
    ]

    static func near(_ a: Double, _ b: Double, band: Double) -> Bool {
        guard b > 0 else { return false }
        return abs(a - b) <= band * b
    }

    /// Other people's deposits of at least `amount` in the window.
    static func cover(amount: Double, symbol: String, others: [Deposit], now: Date) -> Int {
        others.filter { $0.symbol == symbol && $0.amount >= amount && now.timeIntervalSince($0.time) <= window }.count
    }

    /// Other people's deposits about `amount`, ever.
    static func alike(amount: Double, symbol: String, others: [Deposit]) -> Int {
        others.filter { $0.symbol == symbol && near($0.amount, amount, band: matchBand) }.count
    }

    /// The round figures at least `reassuring` other people put in over the
    /// window, most deposited first.
    static func common(symbol: String, others: [Deposit], now: Date) -> [Double] {
        let recent = others.filter { $0.symbol == symbol && now.timeIntervalSince($0.time) <= window }
        var counted: [(round: Double, n: Int)] = []
        for r in rounds[symbol] ?? [] {
            let n = recent.filter { near($0.amount, r, band: roundBand) }.count
            if n >= reassuring { counted.append((r, n)) }
        }
        counted.sort { a, b in a.n != b.n ? a.n > b.n : a.round < b.round }
        return counted.map { $0.round }
    }

    enum Leak: Equatable {
        case uniqueAmount(fix: Double?)
        case toDepositor(fix: Bool)
        case restToDepositor
        case addsUp
        case fresh
        case thin(Int)
        case unusualDeposit(fix: Double?)
    }

    /// What a send takes from deposits already sent from.
    struct Rest: Equatable {
        /// Some of it is the rest of one.
        var touched = false
        /// It takes the last of one.
        var emptied = false
        /// You hold one, whether or not this send takes from it.
        var held = false
    }

    /// `notes` in the order a send spends them, `spent` the amount and its
    /// fee, `all` when nothing is left behind.
    static func rest(notes: [(worth: Double, partSent: Bool)], spent: Double, all: Bool) -> Rest {
        var out = Rest(held: notes.contains(where: \.partSent))
        var before = 0.0
        for note in notes {
            guard all || before < spent else { break }
            before += note.worth
            guard note.partSent else { continue }
            out.touched = true
            if all || before <= spent { out.emptied = true }
        }
        return out
    }

    /// What a send gives away, worst first, and how many deposits cover it
    /// (nil with no history read).
    static func send(amount: Double, symbol: String, all: Bool, recipient: String?,
                     own: [Deposit], others: [Deposit], rest: Rest = Rest(), newest: Date?, now: Date) -> (leaks: [Leak], cover: Int?) {
        guard amount > 0 else { return ([], nil) }
        var leaks: [Leak] = []
        let mine = own.filter { $0.symbol == symbol }
        let read = !others.isEmpty
        if read, mine.contains(where: { near(amount, $0.amount, band: matchBand) }),
           alike(amount: amount, symbol: symbol, others: others) == 0 {
            let fix = common(symbol: symbol, others: others, now: now).filter { $0 < amount * (1 - matchBand) }.max()
            leaks.append(.uniqueAmount(fix: fix))
        }
        if let to = recipient?.lowercased(), mine.contains(where: { $0.depositor == to }) {
            if rest.touched { leaks.append(.restToDepositor) } else if !all { leaks.append(.toDepositor(fix: !rest.held)) }
        }
        if rest.emptied { leaks.append(.addsUp) }
        if let newest, now.timeIntervalSince(newest) < settleTime { leaks.append(.fresh) }
        guard read else { return (leaks, nil) }
        let n = cover(amount: amount, symbol: symbol, others: others, now: now)
        if n < reassuring { leaks.append(.thin(n)) }
        return (leaks, n)
    }

    /// What moving `amount` in gives away; `fits` are the amounts that fit.
    static func deposit(amount: Double, symbol: String, others: [Deposit], fits: [Double], now: Date) -> [Leak] {
        guard amount > 0, !others.isEmpty, alike(amount: amount, symbol: symbol, others: others) == 0 else { return [] }
        let common = Set(common(symbol: symbol, others: others, now: now))
        let fix = fits.filter { common.contains($0) }.min { abs($0 - amount) < abs($1 - amount) }
        return [.unusualDeposit(fix: fix)]
    }

    // MARK: - Reading the logs

    /// One page of an Etherscan-shaped `module=logs` answer (Routescan's) for
    /// a router into deposits. Blockscout padded `topics` with null. Data words:
    /// shares, underlyingIn, sharesOut.
    static func parse(_ json: Any?, symbol: String, decimals: Int) -> [Deposit] {
        guard let root = json as? [String: Any], let logs = root["result"] as? [[String: Any]] else { return [] }
        return logs.compactMap { log in
            guard let topics = log["topics"] as? [Any], topics.count >= 2,
                  let who = topics[1] as? String, who.count >= 40,
                  let data = log["data"] as? String, data.count >= 2 + 128,
                  let tx = (log["transactionHash"] as? String)?.lowercased(),
                  let stamp = hexInt(log["timeStamp"]), let index = hexInt(log["logIndex"])
            else { return nil }
            let word = String(data.dropFirst(2 + 64).prefix(64))
            guard let raw = Double(hexDecimal(word)) else { return nil }
            return Deposit(symbol: symbol, amount: raw / pow(10, Double(decimals)),
                           time: Date(timeIntervalSince1970: TimeInterval(stamp)),
                           depositor: "0x" + who.suffix(40).lowercased(), tx: tx, id: "\(tx):\(index)")
        }
    }

    static func hexInt(_ any: Any?) -> Int? {
        guard let s = any as? String else { return nil }
        return s.hasPrefix("0x") ? Int(s.dropFirst(2), radix: 16) : Int(s)
    }

    /// A 256-bit hex word as a decimal string, digit by digit (no overflow).
    static func hexDecimal(_ hex: String) -> String {
        var digits: [Int] = [0]
        for c in hex {
            guard var carry = c.hexDigitValue else { return "0" }
            for i in 0..<digits.count {
                let v = digits[i] * 16 + carry
                digits[i] = v % 10
                carry = v / 10
            }
            while carry > 0 { digits.append(carry % 10); carry /= 10 }
        }
        return String(digits.reversed().map { Character(String($0)) }).replacingOccurrences(of: "^0+(?=.)", with: "", options: .regularExpression)
    }

    /// The demo's pool: the round deposits counted on Ethereum 2026-12-17,
    /// spread over the last 60 days. No host is asked.
    static func demo(now: Date) -> [Deposit] {
        let counted: [(String, Double, Int)] = [
            ("ETH", 0.01, 58), ("ETH", 0.1, 55), ("ETH", 1, 48), ("ETH", 0.005, 43), ("ETH", 10, 31),
            ("ETH", 5, 18), ("ETH", 0.5, 13), ("ETH", 0.02, 11), ("ETH", 2, 11), ("ETH", 0.2, 10),
            ("USDC", 1000, 33), ("USDC", 100, 30), ("USDC", 10000, 18), ("USDC", 5000, 16), ("USDC", 500, 12),
            ("USDC", 50, 10), ("USDC", 2000, 10), ("USDC", 10, 9), ("USDC", 20, 6),
            ("USDT", 1000, 19), ("USDT", 100, 10), ("USDT", 20, 6), ("USDT", 500, 6), ("USDT", 50, 5),
        ]
        var out: [Deposit] = []
        for (symbol, amount, n) in counted {
            for i in 0..<n {
                let id = "demo:\(symbol):\(amount):\(i)"
                out.append(Deposit(symbol: symbol, amount: amount,
                                   time: now.addingTimeInterval(-Double((i * 7919) % 60 + 1) * 86400),
                                   depositor: "0xdemo\(i)", tx: id, id: id))
            }
        }
        return out
    }
}
