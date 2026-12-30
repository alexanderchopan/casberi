import Foundation

/// **RECEIVE, EVERY PLACE ON ONE PAGE IN ONE SHAPE (user: "i'm
/// not sure why we need those little eyes for more information … all the
/// information should be on the main page", retiring the ⓘ).** Every
/// place answers the same questions, in the same order, as labelled lines
/// under its name, so the places compare down the page:
///
/// - **From:** who can pay it. The line under a private card's name
///   (`line`), so it is not said twice. Short enough to stand beside Copy
///   whole: nothing on a card is cut short (owner, 2026-12-24: "no
///   truncation please"), so Safe's networks are its On line.
/// - **Takes:** the tokens it accepts, by network where that differs.
/// - **At least:** its minimum, where it has one (Privacy Pools).
/// - **Ready:** how long until the money is yours to use.
/// - **Earns:** what it earns there.
/// - **Gas:** where a token must bring ETH with it (Privacy Pools).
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

        /// "1.2–2.0%", one figure when only one is read.
        var earnsRange: String? {
            let read = [ethRate, usdcRate].compactMap { $0 }.filter { $0 > 0 }.sorted()
            guard let low = read.first, let high = read.last else { return nil }
            func p(_ r: Double) -> String { (r * 100).formatted(.number.precision(.fractionLength(1))) }
            return low == high ? "\(p(low))%" : "\(p(low))–\(p(high))%"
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

        /// "1.2–2.0%, after a 20% fee", Earns' value; "Interest" unread.
        var earnsWords: String {
            guard let range = earnsRange else { return String(localized: "Interest") }
            return feePercent.map { String(localized: "\(range), after a \($0)% fee") } ?? range
        }

        /// Earns for the token asked: its own rate where one is read, the
        /// range for a token with none of its own.
        func earnsWords(for asked: String?) -> String {
            let rate: Double? = switch asked?.uppercased() {
            case "ETH": ethRate
            case "USDC": usdcRate
            default: nil
            }
            guard let rate, rate > 0 else { return earnsWords }
            let one = (rate * 100).formatted(.number.precision(.fractionLength(1))) + "%"
            return feePercent.map { String(localized: "\(one), after a \($0)% fee") } ?? one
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
        case .starfish: ReceiveAsk.Door.starfish.takes.words
        case .public: String(localized: "From any wallet or exchange")
        }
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

    /// What was asked, to send with the address: "USDC on Base".
    static func asked(_ ask: ReceiveAsk) -> String? {
        switch (ask.token, ask.network) {
        case (let token?, let network?): String(localized: "\(token) on \(network)")
        case (let token?, nil): token
        case (nil, let network?): String(localized: "On \(network)")
        case (nil, nil): nil
        }
    }

    /// What a card that does not answer would take, said at the head of it
    /// once it is opened.
    static func lacks(_ lack: ReceiveAsk.Lack) -> String {
        switch lack {
        case .token(let takes):
            // A long list is cut to what a card's line holds, with its count.
            guard takes.count > 4 else { return String(localized: "Takes \(takes.joined(separator: ", "))") }
            return String(localized: "Takes \(takes.prefix(3).joined(separator: ", ")) and \(takes.count - 3) more")
        case .network(let token?, let on):
            return String(localized: "\(token) on \(on.joined(separator: ", ")) only")
        case .network(nil, let on):
            return String(localized: "Only on \(on.joined(separator: ", "))")
        }
    }

    /// **WHAT AN ACCOUNT KEEPS PRIVATE (owner, 2026-12-23).** The one line at
    /// the head of its open card: "How your accounts work", Settings' own
    /// page, said this and is gone, and the card is where you choose one. The
    /// Safe's needs none.
    ///
    /// **BOTH HALVES, ALWAYS (owner, 2026-12-23: "if you pay someone from your
    /// aztec address out to ethereum it still shows an address right").** What
    /// is hidden is hidden inside: any payout lands on Ethereum with its
    /// address and amount for all to read. Who sends it differs: a relayer
    /// (Privacy Pools), a broadcaster (Railgun), Tacit itself, and for Aztec
    /// whoever claims it off the bridge, a one-time address or, without
    /// private ETH, your public account, which Send says before it goes
    /// (`finishLinksYou`).
    ///
    /// **ONE SHAPE ON ALL FOUR (owner, 2026-12-23, "Apply both").** "Not who
    /// sent it" is why anyone uses these, and the first lines left it out.
    /// Privacy Pools has no account-to-account send here, so its line claims
    /// none, and is the others' second sentence word for word (2026-12-24); Tacit's keeps what its servers read and stays two lines.
    /// Aztec's claims no "not sender" (2026-12-24): with no private ETH a
    /// payout is claimed from your public account, which Send says as it
    /// goes (`finishLinksYou`), never the card (owner: "aztec is complicated").
    static func about(_ place: Place) -> String? {
        switch place {
        case .aztec: String(localized: "Private between Aztec accounts. Paying out shows address and amount.")
        case .pools: String(localized: "Paying out shows address and amount, not sender.")
        case .railgun: String(localized: "Private between Railgun accounts. Paying out shows address and amount, not sender.")
        case .tacit: String(localized: "Tacit's servers read your TAC. Paying out shows address and amount, not sender.")
        case .public, .tacitETH, .tacitDeposit, .starfish: nil
        }
    }

    /// `tacitNetwork` is the network Tacit's deposit address belongs to
    /// (`TacitAccount.Reading.receiveNetwork`): each network has its own, so
    /// the line names the one this address was read on. Nil (a
    /// reading kept before it was recorded) draws no On line, never a guess.
    ///
    /// **A LINE THAT SAYS NOTHING IS NOT DRAWN (user, 2026-12-07, of the
    /// board "Receive · refined": "i like it do it").** "Earns · Nothing"
    /// stood on five places; Earns stays where there is something. Privacy
    /// Pools' Gas line is shorter by Ethereum when `poolsGasCovered`: with
    /// private ETH to pay it, the app tops the address up itself there, and
    /// only there (2026-12-24).
    ///
    /// `poolsTakes` is a line a network (`ReceivePools.takes`): "ETH, USDC,
    /// USDG" on "Base, Ethereum, Robinhood" read as any of them on any, and
    /// a dollar on the wrong one is never moved in.
    static func facts(_ place: Place, networks: String, poolsTakes: [Fact], pools: Pools,
                      tacitNetwork: String? = nil, poolsGasCovered: Bool = false, asked: String? = nil) -> [Fact] {
        // "Takes" here is what a place accepts; Move uses the word for time (MovePrivate), so its own key.
        let takes = String(localized: "Takes (accepts)", defaultValue: "Takes"), on = String(localized: "On (network)", defaultValue: "On"), from = String(localized: "From")
        let ready = String(localized: "Ready"), earns = String(localized: "Earns")
        switch place {
        case .public:
            return [Fact(label: takes, value: ReceiveAsk.Door.public.takes.words),
                    Fact(label: on, value: networks),
                    Fact(label: ready, value: String(localized: "In seconds"))]
        case .pools:
            // Asked a token, the card says that token's lines and nothing
            // about the others: `poolsTakes` is then where it is taken.
            var lines = poolsTakes
            if let least = pools.leastWords(for: asked) { lines.append(Fact(label: String(localized: "At least"), value: least)) }
            lines += [Fact(label: ready, value: String(localized: "15 min to a few hours")),
                      Fact(label: earns, value: pools.earnsWords(for: asked))]
            // ETH pays its own gas.
            if asked?.uppercased() != "ETH" {
                lines.append(Fact(label: String(localized: "Gas"), value: poolsGasCovered
                    ? String(localized: "USDC on Base and USDG need ETH sent too")
                    : String(localized: "USDC and USDG need ETH sent too")))
            }
            return lines
        case .railgun:
            return [Fact(label: takes, value: ReceiveAsk.Door.railgun.takes.words)]
        case .aztec:
            return [Fact(label: takes, value: ReceiveAsk.Door.aztec.takes.words),
                    Fact(label: ready, value: String(localized: "In about 20 seconds"))]
        // Your Tacit chain address: private TAC, from another Tacit account.
        case .tacit:
            return [Fact(label: takes, value: ReceiveAsk.Door.tacit.takes.words),
                    Fact(label: on, value: String(localized: "Tacit chain")),
                    Fact(label: earns, value: String(localized: "A share of Tacit's fees"))]
        // Your Tacit address: private ETH, Tacit to Tacit.
        case .tacitETH:
            return [Fact(label: takes, value: ReceiveAsk.Door.tacitETH.takes.words),
                    Fact(label: on, value: "Ethereum, Robinhood")]
        // The pool's deposit address: ETH sent here goes private.
        case .tacitDeposit:
            var lines = [Fact(label: takes, value: ReceiveAsk.Door.tacitDeposit.takes.words)]
            if let tacitNetwork, !tacitNetwork.isEmpty {
                lines.append(Fact(label: on, value: tacitNetwork))
            }
            return lines + [
                    Fact(label: ready, value: String(localized: "In a few minutes"))]
        // Your Starfish address: Tacit's second chain, Starfish to Starfish.
        case .starfish:
            return [Fact(label: takes, value: ReceiveAsk.Door.starfish.takes.words),
                    Fact(label: from, value: String(localized: "Another Starfish account")),
                    Fact(label: ready, value: String(localized: "In about 5 minutes"))]
        }
    }
}
