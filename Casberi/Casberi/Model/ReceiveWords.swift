import Foundation

/// **WHAT RECEIVE'S TWO CARDS SAY.** At rest, a name and nothing else: every
/// line that stood under a place (who pays it, what it takes, on what, how
/// soon, the least, its gas) took an expert to read, and was read before
/// anyone had said what they are paid in. So a card speaks when there is
/// something to say, in two short lines:
///
/// - **Copied:** where to send, the least, and what it must bring with it.
/// - **Money came in:** what arrived, and the one thing it needs.
/// - **Nothing private fits what was asked:** what would.
///
/// Share says the same as a sentence to whoever pays, with the address whole
/// on a line of its own, so it can be copied out of the message.
///
/// Every line is written from the address's own door (`ReceiveAsk.given`),
/// so an address is never given for something its words deny.
///
/// Live figures (Privacy Pools' minimums, its rates and fee) are read by
/// `PrivateMoneyStore.readYield`; unread, a line says what it can without a
/// number, never a guessed one. The demo reads nothing and shows the figures
/// measured 2026-11-22.
///
/// UNMEASURED, said here so it is not mistaken for measured: Privacy Pools'
/// "a few hours" is the user's range (15 minutes to a few hours); Railgun's
/// "an hour" is its screening of money moved in.
enum ReceiveWords {
    /// Privacy Pools' live figures, as words.
    struct Pools {
        /// "$11", or nil unread.
        var dollarsAtLeast: String?
        /// "0.005 ETH", or nil unread.
        var ethAtLeast: String?
        var usdcRate: Double?
        var ethRate: Double?
        /// "20", or nil unread.
        var feePercent: String?
        /// The two minimums as numbers, for an amount typed to check against.
        var dollars: Double?
        var eth: Double?

        static let demo = Pools(dollarsAtLeast: "$11", ethAtLeast: "0.005 ETH",
                                usdcRate: 0.0203, ethRate: 0.012, feePercent: "20", dollars: 11, eth: 0.005)

        /// Privacy Pools' figures as Receive says them, read off the store;
        /// the demo's are fixed.
        @MainActor static var current: Pools {
            guard !DemoMode.isActive else { return .demo }
            let store = PrivateMoneyStore.shared
            return Pools(
                dollarsAtLeast: dollars(minimumUnits: store.minimumUnits(symbol: "USDC")),
                ethAtLeast: eth(minimumWei: store.minimumUnits(symbol: "ETH")),
                usdcRate: store.yieldRate(symbol: "USDC"), ethRate: store.yieldRate(symbol: "ETH"),
                feePercent: store.yieldFeePercent(symbol: "USDC"),
                dollars: dollarsNumber(minimumUnits: store.minimumUnits(symbol: "USDC")),
                eth: ethNumber(minimumWei: store.minimumUnits(symbol: "ETH")))
        }

        /// "$11 or 0.005 ETH", both at once.
        var leastWords: String? {
            switch (dollarsAtLeast, ethAtLeast) {
            case let (d?, e?): String(localized: "\(d) or \(e)")
            case let (d?, nil): d
            case let (nil, e?): e
            default: nil
            }
        }

        /// The pool's smallest deposit, rounded up, with room for the move's
        /// fees: whole dollars for USDC (10.07 → $11), and a thousandth of an
        /// ETH over its rounded-up minimum (0.004 → 0.005 ETH), which is the
        /// gas reserve the move holds back at today's price.
        static func dollars(minimumUnits: String?) -> String? {
            dollarsNumber(minimumUnits: minimumUnits).map { "$" + String(Int($0)) }
        }
        static func dollarsNumber(minimumUnits: String?) -> Double? {
            guard let u = minimumUnits.flatMap(Double.init), u > 0 else { return nil }
            return (u / 1_000_000).rounded(.up)
        }
        static func eth(minimumWei: String?) -> String? {
            ethNumber(minimumWei: minimumWei).map { $0.formatted(.number.precision(.fractionLength(3))) + " ETH" }
        }
        static func ethNumber(minimumWei: String?) -> Double? {
            guard let w = minimumWei.flatMap(Double.init), w > 0 else { return nil }
            return ((w / 1e15).rounded(.up) + 1) / 1000
        }
    }

    /// What is true of the addresses just now, read by the page and handed
    /// down, so what is said can be checked with no store.
    struct Terms {
        var pools = Pools()
        /// The least worth moving into Railgun, in dollars.
        var railgunLeast: Double?
        /// Your private ETH pays a one-time address's gas on Ethereum, where
        /// alone the app can: then only the other networks need ETH sent.
        var gasCovered = false
        /// The least worth finishing at Tacit's own address for a token.
        var tacitLeast: [String: Double] = [:]
    }

    // MARK: - Names

    static func name(_ id: String) -> String {
        switch id {
        case "aztec": "Aztec"
        case "pools": "Privacy Pools"
        case "railgun", "railgunOpen": "Railgun"
        case "tacit": "Tacit"
        case "tacitID": "Tacit ID"
        default: String(localized: "Public")
        }
    }

    /// Its name as one address: Starfish's stands in the Tacit ID's place for
    /// the tokens the ID does not take.
    static func name(_ id: String, _ door: ReceiveAsk.Door?) -> String {
        door?.from == .starfish ? payer(.starfish) : name(id)
    }

    /// "Ethereum, Base or Robinhood".
    static func or(_ words: [String]) -> String {
        guard words.count > 1, let last = words.last else { return words.first ?? "" }
        return String(localized: "\(words.dropLast().joined(separator: ", ")) or \(last)")
    }

    /// The place whose accounts alone pay this address.
    static func payer(_ from: ReceiveAsk.From) -> String {
        switch from {
        case .aztec: "Aztec"
        case .railgun: "Railgun"
        case .starfish: "Starfish"
        case .tacit, .anyWallet: "Tacit"
        }
    }

    /// Who can pay an address, where a place gives two.
    static func payers(_ door: ReceiveAsk.Door?) -> String {
        guard let door, !door.anyWallet else { return String(localized: "Any wallet") }
        return String(localized: "\(payer(door.from)) wallets")
    }

    /// What an address takes, named: four tokens or more are a list, fewer
    /// read as a choice.
    private static func named(_ takes: ReceiveAsk.Takes) -> String {
        switch takes {
        case .any, .ethereum: takes.words
        case .tokens(let list): list.count < 4 ? or(list) : list.joined(separator: ", ")
        }
    }

    // MARK: - The least, and the gas

    private static let dollars = ["USDC", "USDG", "USDT", "DAI"]

    /// The least a place takes of what was asked, as words, and as a number
    /// where an amount typed in that token can be held against it. Nil where
    /// there is none, or it is not read.
    static func least(_ id: String, _ door: ReceiveAsk.Door, token: String?, _ terms: Terms) -> (words: String, number: Double?)? {
        guard door.anyWallet else { return nil }
        switch id {
        case "pools":
            guard let token = token?.uppercased() else { return terms.pools.leastWords.map { ($0, terms.pools.dollars) } }
            if token == "ETH" { return terms.pools.ethAtLeast.map { ($0, terms.pools.eth) } }
            return terms.pools.dollarsAtLeast.map { ($0, terms.pools.dollars) }
        case "railgunOpen":
            guard let floor = terms.railgunLeast else { return nil }
            let least = floor.rounded(.up) + 1
            // No token asked, an amount is dollars.
            return ("$" + String(Int(least)), token.map { dollars.contains($0.uppercased()) } ?? true ? least : nil)
        case "tacit":
            guard let token, door.single, let least = terms.tacitLeast[token] else { return nil }
            return (least.formatted(.number.precision(.significantDigits(1...2)).rounded(rule: .up)) + " " + token, least)
        default: return nil
        }
    }

    /// Where a token sent to a one-time address must bring ETH with it to be
    /// moved in. ETH pays its own. None asked, only where every token the
    /// address takes must.
    static func needsETH(_ id: String, _ door: ReceiveAsk.Door, token: String?, _ terms: Terms) -> [String] {
        var asked = [token].compactMap { $0 }
        if token == nil, case .tokens(let list) = door.takes { asked = list }
        guard ["pools", "railgunOpen"].contains(id), !asked.isEmpty, !asked.contains(where: { $0.uppercased() == "ETH" }) else { return [] }
        return door.on.filter { $0 != ReceiveAsk.Door.ethereum || !terms.gasCovered }
    }

    // MARK: - The two lines

    /// What a copied address says: where to send and the least, and what it
    /// must bring; for one an ordinary wallet cannot pay, which wallets can,
    /// then what they can send. In that order: "Ethereum tokens" over "Only
    /// from Railgun wallets" read as two rules at odds.
    /// Wallets, never the place alone: "Only from Tacit" read as if TAC on
    /// Ethereum could not get there, and Railgun's own app pays a Railgun
    /// address out of public money.
    static func lines(_ id: String, _ door: ReceiveAsk.Door, token: String?, _ terms: Terms) -> [String] {
        guard door.anyWallet else {
            return [String(localized: "Only from \(payer(door.from)) wallets"), token == nil ? named(door.takes) : nil].compactMap { $0 }
        }
        let on = or(door.on), least = least(id, door, token: token, terms)?.words
        // Nothing asked of it but where: the tokens, then the rest.
        guard let token else {
            if id == "public" { return [named(door.takes), String(localized: "On \(on)")] }
            if door.on.count > 1 {
                return [String(localized: "\(named(door.takes)) on \(on)"), least.map { String(localized: "At least \($0)") }].compactMap { $0 }
            }
            if !needsETH(id, door, token: nil, terms).isEmpty {
                return [String(localized: "\(named(door.takes)) on \(on)"),
                        least.map { String(localized: "At least \($0), add a little ETH") } ?? String(localized: "Add a little ETH")]
            }
            return [named(door.takes), least.map { String(localized: "On \(on), at least \($0)") } ?? String(localized: "On \(on)")]
        }
        // ETH's least is the longer, and needs no second line for its gas.
        if token.uppercased() == "ETH" {
            return [String(localized: "On \(on)"), least.map { String(localized: "At least \($0)") }].compactMap { $0 }
        }
        let need = needsETH(id, door, token: token, terms)
        return [least.map { String(localized: "On \(on), at least \($0)") } ?? String(localized: "On \(on)"),
                need.isEmpty ? nil : need.count == door.on.count ? String(localized: "Add a little ETH")
                    : String(localized: "On \(or(need)), add a little ETH")].compactMap { $0 }
    }

    /// What the card says where nothing private fits what was asked.
    static func lacks(_ lack: ReceiveAsk.Lack, token: String?) -> String {
        switch lack {
        case .on(let names): String(localized: "Only on \(or(names))")
        case .from(let names): String(localized: "Only from \(or(names)) wallets")
        case .token: String(localized: "Does not take \(token ?? "")")
        }
    }

    /// How soon money sent there is private, in a word beside its name, where
    /// two places an ordinary wallet can pay stand to be chosen between.
    static func soon(_ id: String) -> String? {
        switch id {
        case "pools": String(localized: "Hours")
        case "railgunOpen": String(localized: "An hour")
        case "tacit": String(localized: "Minutes")
        default: nil
        }
    }

    // MARK: - Share

    /// An amount as typed, in either decimal mark; nil for anything else.
    /// A mark that may as well part thousands ("1,000" where a point is the
    /// decimal) is not an amount: read as one it asked for a thousandth.
    static func amount(_ typed: String, mark: String = Locale.current.decimalSeparator ?? ".") -> String? {
        let written = typed.trimmingCharacters(in: .whitespaces), other = mark == "," ? "." : ","
        if let at = written.range(of: other), written[at.upperBound...].count == 3, !["", "0"].contains(written[..<at.lowerBound]) { return nil }
        let plain = written.replacingOccurrences(of: ",", with: ".")
        guard plain.range(of: #"^[0-9]{0,12}(\.[0-9]{0,18})?$"#, options: .regularExpression) != nil,
              let number = Double(plain), number > 0 else { return nil }
        let bare = plain.hasSuffix(".") ? String(plain.dropLast()) : plain
        return bare.hasPrefix(".") ? "0" + bare : bare
    }

    /// The least, where the amount typed is under it: what is sent below it
    /// is not moved in, and whoever pays is the one who has to know.
    static func under(_ typed: String, _ id: String, _ door: ReceiveAsk.Door, token: String?, _ terms: Terms) -> String? {
        guard let typed = amount(typed).flatMap(Double.init), let least = least(id, door, token: token, terms),
              let number = least.number, typed < number else { return nil }
        // No token asked, the amount is dollars.
        return token == nil ? "$" + String(Int(number)) : least.words
    }

    /// The message: what to send and where, the least while no amount says
    /// it, what it must bring, and the address on a line of its own.
    static func message(_ id: String, _ door: ReceiveAsk.Door, token: String?, typed: String, to address: String,
                        named who: String? = nil, _ terms: Terms) -> String {
        let plain: String = switch door.takes {
        case .any: String(localized: "any token")
        case .ethereum: String(localized: "any Ethereum token")
        case .tokens(let list): or(list)
        }
        let sum = amount(typed)
        let what = token.map { token in sum.map { "\($0) \(token)" } ?? token }
            ?? sum.map { String(localized: "$\($0) in \(plain)") } ?? plain
        let least = least(id, door, token: token, terms)
        // Held against the amount already, unless it could not be.
        let words = sum == nil || token != nil && least?.number == nil ? least?.words : nil
        var lines: [String] = []
        if !door.anyWallet {
            let from = payer(door.from)
            lines = [who.map { String(localized: "Send \(what) from your \(from) wallet to \($0).") } ?? String(localized: "Send \(what) from your \(from) wallet.")]
        } else if let words {
            lines = [String(localized: "Send \(what) on \(or(door.on)), at least \(words).")]
        } else {
            lines = [String(localized: "Send \(what) on \(or(door.on)).")]
        }
        let need = needsETH(id, door, token: token, terms)
        if !need.isEmpty {
            lines.append(need.count == door.on.count ? String(localized: "Add a little ETH too.")
                         : String(localized: "On \(or(need)), add a little ETH too."))
        }
        return lines.joined(separator: " ") + "\n" + address
    }

    // MARK: - Money that came in

    /// What came to an address, and where it stands.
    struct News: Equatable {
        enum Stage: Equatable {
            /// Yours already: public money, or a payment inside a place.
            case here
            /// On its way in, and how long that usually takes.
            case goingIn(hour: Bool)
            /// Paid on another network, crossing to Ethereum first.
            case crossing(from: String)
            case isPrivate
            /// Under the least, which is nil where it was not read.
            case tooLittle(least: String?)
            /// No ETH beside it for its move. `pays`: an account of yours can.
            case needsETH(pays: Bool)
            /// The same, on another network, where only whoever holds the
            /// address can send it.
            case needsETHOn(String)
            /// Sent back twice on its way: it stays where it is.
            case stays(on: String)
            /// At Tacit's own address, which you finish.
            case toFinish
            case notMoved
            case refused
            /// The look itself failed, in its own words.
            case unread(String)
        }
        enum Tone: Equatable { case plain, good, warn, bad }
        /// The one thing it needs from you.
        enum Act: Equatable { case pay, finish, again }

        /// The address or payment this is about.
        let id: String
        let place: String
        /// "" where it came to several tokens.
        let token: String
        /// "50 USDC".
        let figure: String
        var stage: Stage

        var lines: [String] {
            switch stage {
            case .here: [String(localized: "\(figure) arrived")]
            case .goingIn(let hour): [String(localized: "\(figure) arrived"), hour ? String(localized: "Usually private in an hour")
                                      : String(localized: "Usually private in a few hours")]
            case .crossing(let from): [String(localized: "On its way from \(from) to Ethereum"), String(localized: "Usually private in a few hours")]
            case .isPrivate: [String(localized: "\(figure) is private")]
            case .tooLittle(let least?): [String(localized: "\(figure) arrived, it needs \(least)"), String(localized: "Send the rest to the same address")]
            case .tooLittle(nil): [String(localized: "\(figure) arrived, too little to move"), String(localized: "Send the rest to the same address")]
            case .needsETH(let pays): [String(localized: "\(figure) arrived, it needs a little ETH"), pays
                                       ? String(localized: "Paying links this address to you") : String(localized: "Send it to the same address")]
            case .needsETHOn(let network): [String(localized: "\(token) on \(network) needs a little ETH"), String(localized: "Send it to the same address")]
            case .stays(let network): [String(localized: "\(token) on \(network) couldn't move"), String(localized: "It stays at this address")]
            case .toFinish: [String(localized: "\(figure) arrived"), String(localized: "Finish to make it private")]
            case .notMoved: [String(localized: "\(figure) didn't move")]
            case .refused: [String(localized: "\(figure) not approved")]
            case .unread(let why): [why]
            }
        }

        var tone: Tone {
            switch stage {
            case .here, .isPrivate: .good
            case .goingIn, .crossing, .toFinish: .plain
            case .tooLittle, .needsETH, .needsETHOn, .stays, .notMoved, .unread: .warn
            case .refused: .bad
            }
        }

        var act: Act? {
            switch stage {
            case .needsETH(pays: true): .pay
            case .toFinish: .finish
            case .notMoved: .again
            default: nil
            }
        }

        /// What it needs comes to the same address, so Copy gives that one
        /// again, never a new one.
        var sameAddress: Bool {
            switch stage {
            case .tooLittle, .needsETHOn, .needsETH(pays: false): true
            default: false
            }
        }

        /// Shown while it is about what is being looked at.
        func speaks(to token: String?) -> Bool {
            guard let token = token?.uppercased(), !self.token.isEmpty else { return true }
            let came = self.token.uppercased()
            // A dollar paid on Robinhood crosses to Ethereum as USDC, and
            // ETH comes into a place as WETH.
            return came == token || token == "ETH" && came == "WETH" || place == "pools" && token == "USDG" && came == "USDC"
        }
    }
}
