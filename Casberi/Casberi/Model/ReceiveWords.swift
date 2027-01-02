import Foundation

/// **RECEIVE, EVERY PLACE ON ONE PAGE IN ONE SHAPE (user: "i'm
/// not sure why we need those little eyes for more information … all the
/// information should be on the main page", retiring the ⓘ).** Every
/// place answers the same questions, in the same order, as labelled lines
/// under its name, so the places compare down the page:
///
/// - **From:** who can pay it, the first line of every open card. It stood
///   by the card's name, under some names and beside others by its length,
///   which pushed a name to its card's edge and read as a jumble; a head is
///   its name and its Copy, open or shut. Nothing on a card is cut short, so
///   Safe's networks follow "any wallet" on this line.
/// - **Takes:** the tokens it accepts, every one named, with its network
///   where that differs (Privacy Pools): a token sent on a network that does
///   not take it is never moved in, so the two are never said apart.
/// - **On:** the networks, where every token is taken on each.
/// - **Ready:** how long until the money is yours to use.
/// - **At least:** its minimum, where it has one (Privacy Pools).
/// - **Gas:** once USDC or USDG is the token asked for, that it must bring
///   ETH with it (Privacy Pools).
///
/// **BEING PAID, AND NOTHING ELSE.** The cards said what each place keeps
/// private on the way out and what it earns: true, and about what happens
/// after the money is in, which Make private compares and Send says as it
/// goes. Under an address they were the lines that took an expert to read,
/// and every card read differently for them.
///
/// Live figures (Privacy Pools' minimums, its rates and fee) are read by
/// `PrivateMoneyStore.readYield`; unread, a line says what it can without a
/// number, never a guessed one. The demo reads nothing and shows the figures
/// measured 2026-11-22.
///
/// Railgun says no Ready (2026-12-24): its hour is the screening of money
/// moved in from a public account (the engine's `ShieldPending`), and this
/// address takes only another Railgun balance's payment, never timed.
///
/// UNMEASURED, said here so it is not mistaken for measured: Aztec's "about 20 seconds" is a send's own time on mainnet (24 s, measured
/// 2026-11-10), arrival also waits on your phone's next sync;
/// Privacy Pools' "15 minutes to a few hours" is the user's range.
enum ReceiveWords {
    enum Place: String, Identifiable {
        case `public`, pools, railgun, aztec, tacit, tacitETH, tacitDeposit, starfish
        var id: String { rawValue }
    }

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

        static let demo = Pools(dollarsAtLeast: "$11", ethAtLeast: "0.005 ETH",
                                usdcRate: 0.0203, ethRate: 0.012, feePercent: "20")

        /// Privacy Pools' figures as Receive says them, read off the store;
        /// the demo's are fixed.
        @MainActor static var current: Pools {
            guard !DemoMode.isActive else { return .demo }
            let store = PrivateMoneyStore.shared
            return Pools(
                dollarsAtLeast: dollars(minimumUnits: store.minimumUnits(symbol: "USDC")),
                ethAtLeast: eth(minimumWei: store.minimumUnits(symbol: "ETH")),
                usdcRate: store.yieldRate(symbol: "USDC"), ethRate: store.yieldRate(symbol: "ETH"),
                feePercent: store.yieldFeePercent(symbol: "USDC"))
        }

        /// "$11 or 0.005 ETH", At least's value.
        var leastWords: String? {
            switch (dollarsAtLeast, ethAtLeast) {
            case let (d?, e?): String(localized: "\(d) or \(e)")
            case let (d?, nil): d
            case let (nil, e?): e
            default: nil
            }
        }

        /// The minimum of the token asked: ETH's own, a dollar's for every
        /// other, both while none is asked.
        func leastWords(for asked: String?) -> String? {
            guard let asked else { return leastWords }
            return asked.uppercased() == "ETH" ? ethAtLeast : dollarsAtLeast
        }

        /// The pool's smallest deposit, rounded up, with room for the move's
        /// fees: whole dollars for USDC (10.07 → $11), and a thousandth of an
        /// ETH over its rounded-up minimum (0.004 → 0.005 ETH), which is the
        /// gas reserve the move holds back at today's price.
        static func dollars(minimumUnits: String?) -> String? {
            guard let u = minimumUnits.flatMap(Double.init), u > 0 else { return nil }
            return "$" + String(Int((u / 1_000_000).rounded(.up)))
        }
        static func eth(minimumWei: String?) -> String? {
            guard let w = minimumWei.flatMap(Double.init), w > 0 else { return nil }
            let thousandths = (w / 1e15).rounded(.up) + 1
            return (thousandths / 1000).formatted(.number.precision(.fractionLength(3))) + " ETH"
        }
    }

    // MARK: - The lines

    /// One labelled line under a place's name; `quiet` draws its value grey
    /// (nothing earned, a fact that is an absence).
    struct Fact: Hashable {
        let label: String
        let value: String
        var quiet = false
    }

    static func name(_ place: Place) -> String {
        switch place {
        case .public: String(localized: "Your public account")
        case .pools: "Privacy Pools"
        case .railgun: "Railgun"
        case .aztec: "Aztec"
        // Tacit's three addresses (from its deleted page), each
        // named by what it takes and who pays it (user: "we
        // cannot do A that is not clear", of folding them to two).
        // Under one "Tacit" head on Receive since 2026-12-07, so the place's
        // name is the head's.
        case .tacit: String(localized: "TAC · from Tacit")
        case .tacitETH: String(localized: "ETH · from Tacit")
        case .tacitDeposit: String(localized: "ETH · from any wallet")
        case .starfish: String(localized: "Starfish · from Starfish")
        }
    }

    /// **WHAT A CARD SAYS UNDER ITS NAME (owner, 2026-12-15).** Who can pay
    /// it, on every card (owner, 2026-12-24, "Standardize them"): the line
    /// that stops a payment sent to the wrong place. Tacit's is its copied
    /// address's own.
    static func line(_ place: Place, tacitNetwork: String? = nil) -> String {
        switch place {
        case .aztec: String(localized: "From Aztec only")
        case .railgun: String(localized: "From Railgun only")
        case .pools: String(localized: "From any wallet or exchange")
        case .tacitDeposit:
            // Each network has its own address, so it is named.
            // Its rows name the token and the network; the
            // head's longer line was cut short beside Copy (2026-12-24).
            String(localized: "From any wallet or exchange")
        case .tacit, .tacitETH: String(localized: "From Tacit only")
        case .starfish: from(.starfish)
        case .public: String(localized: "From any wallet or exchange")
        }
    }

    /// The same for one more address inside an open card, where what it takes
    /// and Copy share the line: four tokens leave no room for "only".
    static func way(_ place: Place) -> String {
        place == .starfish ? String(localized: "From Starfish") : line(place)
    }

    /// Who can pay a card for what Receive was asked, said on the lit card.
    static func from(_ who: ReceiveAsk.From) -> String {
        switch who {
        // An exchange is where most payments come from, and "wallet" left
        // people asking whether one counts.
        case .anyWallet: String(localized: "From any wallet or exchange")
        case .aztec: String(localized: "From Aztec only")
        case .railgun: String(localized: "From Railgun only")
        case .tacit: String(localized: "From Tacit only")
        case .starfish: String(localized: "From Starfish only")
        }
    }

    /// Who can pay, as the value of an open card's From line.
    static func who(_ from: ReceiveAsk.From) -> String {
        switch from {
        case .anyWallet: String(localized: "Any wallet or exchange")
        case .aztec: String(localized: "Aztec only")
        case .railgun: String(localized: "Railgun only")
        case .tacit: String(localized: "Tacit only")
        case .starfish: String(localized: "Starfish only")
        }
    }

    /// An open card's first line: who can pay it.
    /// **ANY WALLET NAMES ITS NETWORKS.** "Any wallet" alone read as any
    /// chain, and money sent on another one is lost: the two are one line.
    static func paidBy(_ from: ReceiveAsk.From, on networks: String = "") -> Fact {
        Fact(label: String(localized: "From"), value: from == .anyWallet && !networks.isEmpty
            ? String(localized: "Any wallet or exchange on \(networks)") : who(from))
    }

    /// How soon money paid here is yours to use, in a word, for a lit card
    /// once a token and a network are asked. Its Ready line says it in full.
    /// Nil where it was never timed: no word, never a guess.
    static func soon(_ place: Place) -> String? {
        switch place {
        case .public, .aztec: return String(localized: "Seconds")
        case .pools: return String(localized: "Hours")
        case .tacitDeposit: return String(localized: "Minutes")
        case .railgun, .tacit, .tacitETH, .starfish: return nil
        }
    }

    /// What was asked, to send with the address: "USDC on Base".
    static func asked(_ ask: ReceiveAsk) -> String? {
        // Railgun and Tacit are who pays, not where: "USDC from Railgun".
        if let network = ask.network, [ReceiveAsk.Door.railgunAccount, ReceiveAsk.Door.tacitAccount].contains(network) {
            return ask.token.map { String(localized: "\($0) from \(network)") } ?? String(localized: "From \(network)")
        }
        switch (ask.token, ask.network) {
        case (let token?, let network?): return String(localized: "\(token) on \(network)")
        case (let token?, nil): return token
        case (nil, let network?): return String(localized: "On \(network)")
        case (nil, nil): return nil
        }
    }

    /// What Share sends: what was asked and the least it takes, then the
    /// address. "USDC on Base, at least $11: 0x…".
    static func shared(_ address: String, asked: String?, least: String?) -> String {
        guard let asked else { return address }
        return (least.map { String(localized: "\(asked), at least \($0)") } ?? asked) + ": \(address)"
    }

    /// What a card that does not answer would take, said at the head of it
    /// once it is opened.
    static func lacks(_ lack: ReceiveAsk.Lack, asked: String? = nil) -> String {
        switch lack {
        case .token(let takes):
            // A list too long for the head's one line is never cut to a
            // count ("and 4 more" names nothing): the head says what was
            // asked is not taken, and the card's Takes lines name every one.
            if takes.count > 4, let asked { return String(localized: "Does not take \(asked)") }
            return String(localized: "Takes \(takes.joined(separator: ", "))")
        case .network(let token?, let on):
            return String(localized: "\(token) on \(on.joined(separator: ", ")) only")
        case .payer(let who): return from(who)
        case .network(nil, let on):
            return String(localized: "Only on \(on.joined(separator: ", "))")
        }
    }

    /// Your Tacit ID's lines: one ID is paid TAC on Tacit's own chain and ETH
    /// in its pool, each named with where, as Privacy Pools' are.
    static var tacitID: [Fact] {
        let takes = String(localized: "Takes (accepts)", defaultValue: "Takes")
        return [Fact(label: takes, value: String(localized: "\("TAC") on \(ReceiveAsk.Door.tacitChain)")),
                Fact(label: "", value: String(localized: "\("ETH") on \("Ethereum, Robinhood")"))]
    }

    /// What one of Tacit's other addresses takes, for its line in the card.
    static func takes(_ place: Place) -> String {
        switch place {
        case .tacit: ReceiveAsk.Door.tacit.takes.words
        case .tacitETH: ReceiveAsk.Door.tacitETH.takes.words
        case .tacitDeposit: ReceiveAsk.Door.tacitDeposit.takes.words
        case .starfish: ReceiveAsk.Door.starfish.takes.words
        case .public: ReceiveAsk.Door.public.takes.words
        case .railgun: ReceiveAsk.Door.railgun.takes.words
        case .aztec: ReceiveAsk.Door.aztec.takes.words
        case .pools: ""
        }
    }

    /// `tacitNetwork` is the network Tacit's deposit address belongs to
    /// (`TacitAccount.Reading.receiveNetwork`): each network has its own, so
    /// the line names the one this address was read on. Nil (a
    /// reading kept before it was recorded) names no network, never a guess.
    ///
    /// **A LINE THAT SAYS NOTHING IS NOT DRAWN.** Privacy Pools' Gas line is
    /// shorter by Ethereum when `poolsGasCovered`: with private ETH to pay
    /// it, the app tops the address up itself there, and only there.
    ///
    /// `poolsTakes` is a line a network (`ReceivePools.takes`): "ETH, USDC,
    /// USDG" on "Base, Ethereum, Robinhood" read as any of them on any, and
    /// a dollar on the wrong one is never moved in.
    static func facts(_ place: Place, networks: String, poolsTakes: [Fact], pools: Pools,
                      tacitNetwork: String? = nil, poolsGasCovered: Bool = false, asked: String? = nil) -> [Fact] {
        // "Takes" here is what a place accepts; Move uses the word for time (MovePrivate), so its own key.
        let takes = String(localized: "Takes (accepts)", defaultValue: "Takes"), on = String(localized: "On (network)", defaultValue: "On")
        let ready = String(localized: "Ready")
        switch place {
        case .public:
            return [paidBy(.anyWallet, on: networks), Fact(label: takes, value: ReceiveAsk.Door.public.takes.words),
                    Fact(label: ready, value: String(localized: "In seconds"))]
        case .pools:
            // Asked a token, the card says that token's lines and nothing
            // about the others: `poolsTakes` is then where it is taken.
            // Asked, that is one line, and From says it.
            var lines = asked == nil ? [paidBy(.anyWallet, on: networks)] + poolsTakes
                : [paidBy(.anyWallet, on: poolsTakes.first?.value ?? "")]
            lines.append(Fact(label: ready, value: String(localized: "15 min to a few hours")))
            if let least = pools.leastWords(for: asked) { lines.append(Fact(label: String(localized: "At least"), value: least)) }
            // Said once a dollar is what is being sent: it must bring ETH
            // with it, and ETH pays its own gas. Unasked, the card is about
            // every token, and the address says so when one arrives short.
            if let asked, ["USDC", "USDG"].contains(asked.uppercased()) {
                lines.append(Fact(label: String(localized: "Gas"), value: poolsGasCovered
                    ? String(localized: "USDC on Base and USDG need ETH sent too")
                    : String(localized: "USDC and USDG need ETH sent too")))
            }
            return lines
        case .railgun:
            return [paidBy(.railgun), Fact(label: takes, value: ReceiveAsk.Door.railgun.takes.words),
                    Fact(label: on, value: ReceiveAsk.Door.railgun.on.joined(separator: ", "))]
        case .aztec:
            return [paidBy(.aztec), Fact(label: takes, value: ReceiveAsk.Door.aztec.takes.words),
                    Fact(label: on, value: ReceiveAsk.Door.aztec.on.joined(separator: ", ")),
                    Fact(label: ready, value: String(localized: "In about 20 seconds"))]
        // Your Tacit chain address: private TAC, from another Tacit account.
        case .tacit:
            return [paidBy(.tacit), Fact(label: takes, value: ReceiveAsk.Door.tacit.takes.words),
                    Fact(label: on, value: String(localized: "Tacit chain"))]
        // Your Tacit address: private ETH, Tacit to Tacit.
        case .tacitETH:
            return [paidBy(.tacit), Fact(label: takes, value: ReceiveAsk.Door.tacitETH.takes.words),
                    Fact(label: on, value: "Ethereum, Robinhood")]
        // The pool's deposit address: ETH sent here goes private.
        case .tacitDeposit:
            return [paidBy(.anyWallet, on: tacitNetwork ?? ""),
                    Fact(label: takes, value: ReceiveAsk.Door.tacitDeposit.takes.words),
                    Fact(label: ready, value: String(localized: "In a few minutes"))]
        // Your Starfish address: Tacit's second chain, Starfish to Starfish.
        case .starfish:
            return [paidBy(.starfish), Fact(label: takes, value: ReceiveAsk.Door.starfish.takes.words),
                    Fact(label: ready, value: String(localized: "In about 5 minutes"))]
        }
    }
}
