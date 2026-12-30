import Foundation

/// **WHAT YOU ASK RECEIVE.** Someone being paid knows two things: the token,
/// and the network it is coming over. Pick the token and the cards that take
/// it stay lit; pick the network and it narrows to the ones that take it
/// there. Each lit card then says who can pay it, which is the line that
/// stops a payment sent to the wrong place. Nothing is ranked and nothing
/// leaves, so a dark card still opens and says why. Reading every place's
/// lines to find the one that takes USDC on Base was the work this does.
///
/// The answers are each address's own facts (`Door`), which Receive's Takes
/// lines are written from too (`ReceiveWords.facts`), so a card is never lit
/// for something its lines deny.
struct ReceiveAsk: Equatable, Sendable {
    /// The token you are paid in, by symbol; nil while none is asked.
    var token: String?
    /// The network it comes over, by name; nil while none is asked.
    var network: String?

    var isEmpty: Bool { token == nil && network == nil }

    /// What an address accepts.
    enum Takes: Equatable, Sendable {
        /// Any token, on the networks it is good on (your public account).
        case any
        /// Any token on Ethereum (Railgun).
        case ethereum
        case tokens([String])

        func has(_ symbol: String) -> Bool {
            let asked = symbol.uppercased()
            switch self {
            case .any, .ethereum:
                return true
            case .tokens(let list):
                let held = list.map { $0.uppercased() }
                // Wrapped ETH is ETH to whoever is paying.
                return held.contains(asked) || (asked == "ETH" && held.contains("WETH"))
            }
        }

        /// Its Takes line on Receive.
        var words: String {
            switch self {
            case .any: String(localized: "Any token")
            case .ethereum: String(localized: "Ethereum tokens")
            case .tokens(let list): list.joined(separator: ", ")
            }
        }
    }

    /// Who can pay an address: any wallet or an exchange, or only an account
    /// inside the place.
    enum From: Equatable, Sendable { case anyWallet, aztec, railgun, tacit, starfish }

    /// One address of a place: who can pay it, what it takes, and the
    /// networks its lines name. An address that names no network answers no
    /// network: a card is lit only for what it says.
    struct Door: Equatable, Sendable {
        let from: From
        let takes: Takes
        var on: [String] = []

        var anyWallet: Bool { from == .anyWallet }

        static let ethereum = "Ethereum", aztecNetwork = "Aztec"
        static var tacitChain: String { String(localized: "Tacit chain") }

        /// Your public account: its networks are the ones it is good on.
        static let `public` = Door(from: .anyWallet, takes: .any)
        static let railgun = Door(from: .railgun, takes: .ethereum, on: [ethereum])
        // On Aztec it is WETH.
        static let aztec = Door(from: .aztec, takes: .tokens(["USDC", "WETH"]), on: [aztecNetwork])
        static var tacit: Door { Door(from: .tacit, takes: .tokens(["TAC"]), on: [tacitChain]) }
        static let tacitETH = Door(from: .tacit, takes: .tokens(["ETH"]), on: [ethereum, "Robinhood"])
        /// The pool's deposit address: its network is the one the reading names.
        static let tacitDeposit = Door(from: .anyWallet, takes: .tokens(["ETH"]))
        static let starfish = Door(from: .starfish, takes: .tokens(["ETH", "TAC", "DAI", "wstETH"]))

        /// An address any wallet can pay: Privacy Pools' one-time address, or
        /// the one Starfish makes for a token.
        static func open(_ symbols: [String], on networks: [String] = []) -> Door {
            Door(from: .anyWallet, takes: .tokens(symbols), on: networks)
        }

        /// The same address, on these networks.
        func on(_ networks: [String]) -> Door { Door(from: from, takes: takes, on: networks) }
    }

    private func fits(_ door: Door) -> Bool {
        (token.map(door.takes.has) ?? true) && (network.map(door.on.contains) ?? true)
    }

    /// Whether a place with these addresses answers everything asked: one
    /// address must fit all of it, never one for the token and another for
    /// the network.
    func answers(_ doors: [Door]) -> Bool { isEmpty || doors.contains(where: fits) }

    /// Who can pay the place for what was asked: any wallet where one of its
    /// fitting addresses takes one, else the place's own accounts. Nil while
    /// nothing is asked, or nothing fits.
    func who(_ doors: [Door]) -> From? {
        guard !isEmpty else { return nil }
        let fitting = doors.filter(fits)
        return fitting.contains(where: \.anyWallet) ? .anyWallet : fitting.first?.from
    }

    /// Why a place does not answer: it takes other tokens, or it takes this
    /// one on other networks.
    enum Lack: Equatable, Sendable {
        case token(takes: [String])
        case network(token: String?, on: [String])
    }

    /// What a dark card would take instead, for its open head. Nil while it
    /// answers, or where its addresses name no network to say.
    func lacks(_ doors: [Door]) -> Lack? {
        guard !isEmpty, !answers(doors) else { return nil }
        let taking = doors.filter { token.map($0.takes.has) ?? true }
        func unique(_ words: [String]) -> [String] { words.reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }
        if taking.isEmpty {
            let named = unique(doors.flatMap { door -> [String] in
                if case .tokens(let list) = door.takes { return list }
                return []
            })
            return named.isEmpty ? nil : .token(takes: named)
        }
        let on = unique(taking.flatMap(\.on))
        return on.isEmpty ? nil : .network(token: token, on: on)
    }

    /// The one place that answers, where exactly one does: its card opens,
    /// since there is nothing left to choose between.
    func only<ID>(_ places: [(id: ID, doors: [Door])]) -> ID? {
        guard !isEmpty else { return nil }
        let lit = places.filter { answers($0.doors) }
        return lit.count == 1 ? lit[0].id : nil
    }

    /// A token typed by hand, as Receive asks it: its symbol in the case the
    /// list writes it, or upper case where the list does not know it.
    static func symbol(typed: String) -> String? {
        let word = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty, word.count <= 12, word.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "." }) else { return nil }
        return tokens.first { $0.uppercased() == word.uppercased() } ?? word.uppercased()
    }

    /// The tokens the Token list offers, in this order: what people are paid in.
    static let tokens = ["ETH", "USDC", "USDT", "DAI", "USDG", "WETH", "WBTC", "wstETH", "TAC"]
    /// The networks the Network list offers, in this order; one a card names
    /// that is not here follows them.
    static var networks: [String] { [Door.ethereum, "Base", "Robinhood", Door.aztecNetwork, Door.tacitChain] }

    /// Those tokens a place on the page takes: a mark no card could answer is
    /// not offered.
    /// The tokens you hold lead, in the order given: what you are paid in is
    /// most often what you already have.
    static func offered(_ places: [[Door]], first held: [String] = []) -> [String] {
        let offered = tokens.filter { symbol in places.contains { ReceiveAsk(token: symbol).answers($0) } }
        let yours = held.reduce(into: [String]()) { out, symbol in
            if let known = offered.first(where: { $0.uppercased() == symbol.uppercased() }), !out.contains(known) { out.append(known) }
        }
        return yours + offered.filter { !yours.contains($0) }
    }

    /// A pick taken back at its bubble: the other stays.
    func without(_ token: Bool) -> ReceiveAsk {
        token ? ReceiveAsk(token: nil, network: network) : ReceiveAsk(token: self.token, network: nil)
    }

    /// Asked, no card in this view answers, and a place in another view
    /// does: the view says so, and nothing is left dark without a way on.
    func elsewhere(_ here: [[Door]], _ there: [Door]) -> Bool {
        !isEmpty && !here.contains(where: answers) && answers(there)
    }

    /// The networks the page's cards name.
    static func networks(_ places: [[Door]]) -> [String] {
        let named = places.flatMap { $0.flatMap(\.on) }
        let known = networks.filter(named.contains)
        return known + named.reduce(into: [String]()) { rest, name in
            if !known.contains(name), !rest.contains(name) { rest.append(name) }
        }
    }

    /// Whether a card here would answer this token on the network asked, or
    /// this network for the token asked: one that would not steps back.
    func live(token symbol: String, _ places: [[Door]]) -> Bool {
        places.contains { ReceiveAsk(token: symbol, network: network).answers($0) }
    }
    func live(network name: String, _ places: [[Door]]) -> Bool {
        places.contains { ReceiveAsk(token: token, network: name).answers($0) }
    }

    /// A tap on a token: asked, or taken back. A network no card takes it on
    /// is let go, so the cards always answer with something.
    func picking(token symbol: String, _ places: [[Door]]) -> ReceiveAsk {
        guard token != symbol else { return ReceiveAsk(token: nil, network: network) }
        return ReceiveAsk(token: symbol, network: live(token: symbol, places) ? network : nil)
    }
    func picking(network name: String, _ places: [[Door]]) -> ReceiveAsk {
        guard network != name else { return ReceiveAsk(token: token, network: nil) }
        return ReceiveAsk(token: live(network: name, places) ? token : nil, network: name)
    }
}
