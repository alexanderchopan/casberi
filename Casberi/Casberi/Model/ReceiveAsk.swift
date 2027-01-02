import Foundation

/// **WHAT YOU ASK RECEIVE.** Someone being paid knows two things: the token,
/// and the network it is coming over. Both are optional. What they leave is
/// asked of every private place's addresses (`Door`), and the Private card
/// gives the one that fits: nobody has to read four places' lines to find the
/// one that takes USDC on Base.
///
/// What a card says once it is copied is written from the same facts
/// (`ReceiveWords.lines`), so an address is never given for something its
/// lines deny.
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
                return list.contains { $0.uppercased() == asked }
            }
        }

        /// Its Takes line on Receive.
        var words: String {
            switch self {
            case .any: String(localized: "Any token")
            case .ethereum: String(localized: "Any token on Ethereum")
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
        /// There is no address yet: one is made for the token, and your
        /// co-signer signs for it.
        var toMake = false
        /// An address for one token alone, so it is offered only once that
        /// token is asked: with none, nobody would know which it takes.
        var single = false

        var anyWallet: Bool { from == .anyWallet }

        /// Aztec's WETH is ETH to whoever pays there. Nowhere else: ETH sent
        /// to a one-time address goes into Privacy Pools, and WETH into
        /// Railgun.
        func has(_ symbol: String) -> Bool {
            takes.has(symbol) || from == .aztec && symbol.uppercased() == "ETH" && takes.has("WETH")
        }

        static let ethereum = "Ethereum", aztecNetwork = "Aztec"
        static var tacitChain: String { String(localized: "Tacit chain") }
        /// The two places the Network list offers beside its networks.
        static let railgunAccount = "Railgun", tacitAccount = "Tacit"

        /// **WHERE IT IS ASKED FOR.** Railgun and Tacit run on Ethereum, yet an
        /// ordinary wallet there cannot pay an address only their accounts can:
        /// lit for Ethereum, the card sent that wallet's money astray. So an
        /// address like that answers its account, never the network under it.
        /// Its lines still name the network (`on`).
        var answersTo: [String] {
            switch from {
            case .railgun: [Self.railgunAccount]
            case .tacit, .starfish: [Self.tacitAccount]
            case .anyWallet, .aztec: on
            }
        }

        /// Your public account: its networks are the ones it is good on.
        static let `public` = Door(from: .anyWallet, takes: .any)
        static let railgun = Door(from: .railgun, takes: .ethereum, on: [ethereum])
        // On Aztec it is WETH.
        static let aztec = Door(from: .aztec, takes: .tokens(["USDC", "WETH"]), on: [aztecNetwork])
        static var tacit: Door { Door(from: .tacit, takes: .tokens(["TAC"]), on: [tacitChain]) }
        /// Your Tacit ID: one address, paid TAC on Tacit's own chain and ETH
        /// in its pool.
        static var tacitID: Door { Door(from: .tacit, takes: .tokens(["TAC", "ETH"]), on: [tacitChain, ethereum, "Robinhood"]) }
        static let tacitETH = Door(from: .tacit, takes: .tokens(["ETH"]), on: [ethereum, "Robinhood"])
        /// The pool's deposit address: its network is the one the reading names.
        static let tacitDeposit = Door(from: .anyWallet, takes: .tokens(["ETH"]), single: true)
        static let starfish = Door(from: .starfish, takes: .tokens(["ETH", "TAC", "DAI", "wstETH"]))

        /// An address any wallet can pay: Privacy Pools' one-time address, on
        /// the networks it is watched on.
        static func open(_ symbols: [String], on networks: [String] = []) -> Door {
            Door(from: .anyWallet, takes: .tokens(symbols), on: networks)
        }

        /// The one Starfish makes for a token any wallet can pay: a plain
        /// Ethereum address. `made` is the one that stands for the token already.
        static func starfishOpen(_ symbols: [String], made: Bool = false) -> Door {
            Door(from: .anyWallet, takes: .tokens(symbols), on: [ethereum], toMake: !made, single: true)
        }

        /// The same address, on these networks.
        func on(_ networks: [String]) -> Door { Door(from: from, takes: takes, on: networks, toMake: toMake, single: single) }
    }

    /// A token that is on one network alone. Your public address takes any
    /// token on any of its networks, and told to send TAC on Base, whoever
    /// pays would look for a token that is not there.
    private static let oneNetwork = ["TAC": Door.ethereum]

    /// The networks an address is good on for the token asked.
    private func good(_ door: Door) -> [String] {
        guard door.takes == .any, let only = token.flatMap({ Self.oneNetwork[$0.uppercased()] }) else { return door.answersTo }
        return door.answersTo.filter { $0 == only }
    }

    /// An address for a single token waits for that token.
    private func fits(_ door: Door) -> Bool {
        (token.map(door.has) ?? !door.single) && (network.map(good(door).contains) ?? true)
    }

    /// Whether a place with these addresses answers everything asked: one
    /// address must fit all of it, never one for the token and another for
    /// the network.
    func answers(_ doors: [Door]) -> Bool { isEmpty || doors.contains(where: fits) }

    /// The one address a place gives for what was asked, which its Copy, its
    /// Share and its words all follow: one any wallet can pay, made already
    /// before one still to be made, and else the first that fits, which only
    /// the place's own accounts pay. Nil where nothing fits.
    func door(_ doors: [Door]) -> Door? {
        let anyone = doors.filter { fits($0) && $0.anyWallet }
        return anyone.first { !$0.toMake } ?? anyone.first ?? doors.first(where: fits)
    }

    /// The same address as one door: everything it takes for what was asked,
    /// and every network it takes it on. Nothing asked, the first door's own
    /// words, which are true of every network they name.
    func given(_ doors: [Door]) -> Door? {
        guard let one = door(doors), !isEmpty else { return door(doors) }
        // Two a place's own accounts pay are two addresses, never one.
        guard one.anyWallet else { return one.on(network.map { [$0] } ?? one.on) }
        let same = doors.filter { fits($0) && $0.from == one.from && $0.toMake == one.toMake && $0.single == one.single }
        let on = network.map { [$0] } ?? Self.unique(same.flatMap { $0.takes == .any ? good($0) : $0.on })
        guard token == nil else { return Door(from: one.from, takes: one.takes, on: on, toMake: one.toMake, single: one.single) }
        let named = same.reduce(into: [String]()) { all, door in
            if case .tokens(let list) = door.takes { all += list.filter { !all.contains($0) } }
        }
        return Door(from: one.from, takes: named.isEmpty ? one.takes : .tokens(named), on: on, toMake: one.toMake, single: one.single)
    }

    /// **WHAT THE PRIVATE CARD CHOOSES BETWEEN.** The places with an address
    /// anyone can pay for what was asked; where there is none, the ones that
    /// take it from their own accounts. Asked Aztec, Railgun or Tacit, that
    /// place. Nothing asked, every place. Empty is nothing private fits.
    func choices<ID>(_ places: [(id: ID, doors: [Door])]) -> [ID] {
        let fitting = places.filter { answers($0.doors) }
        guard !isEmpty else { return fitting.map(\.id) }
        let anyone = fitting.filter { door($0.doors)?.anyWallet == true }
        return (anyone.isEmpty ? fitting : anyone).map(\.id)
    }

    /// Every place that takes what was asked, its own accounts' ones too: what
    /// a tap on the card lists. One that makes an address a token at a time
    /// stands there before a token is asked: its key asks which.
    func listed<ID>(_ places: [(id: ID, doors: [Door])]) -> [ID] {
        places.filter { answers($0.doors) || waits($0.doors) }.map(\.id)
    }

    /// Whether it has an address for this network once a token is asked.
    private func waits(_ doors: [Door]) -> Bool {
        token == nil && doors.contains { $0.single && (network.map($0.answersTo.contains) ?? true) }
    }

    /// Why nothing private fits, and so what would.
    enum Lack: Equatable, Sendable {
        /// No place takes the token.
        case token
        /// It is taken, on these networks.
        case on([String])
        /// Only these places' own accounts pay it.
        case from([String])
    }

    /// Nil while something fits.
    func lack(_ places: [[Door]]) -> Lack? {
        guard !isEmpty, !places.contains(where: answers) else { return nil }
        let taking = places.flatMap { $0 }.filter { token.map($0.has) ?? true }
        let on = Self.unique(taking.filter(\.anyWallet).flatMap(\.on))
        if !on.isEmpty { return .on(on) }
        let from = Self.unique(taking.flatMap(\.answersTo))
        return from.isEmpty ? .token : .from(from)
    }

    /// What a tap on the card that nothing fits asks instead: the one network
    /// that takes the token, or any where several do. Nil where no network
    /// would help.
    func instead(_ places: [[Door]]) -> ReceiveAsk? {
        switch lack(places) {
        case .on(let names)?, .from(let names)?: ReceiveAsk(token: token, network: names.count == 1 ? names[0] : nil)
        case .token?, nil: nil
        }
    }

    private static func unique(_ words: [String]) -> [String] { words.reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }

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
    static var networks: [String] {
        [Door.ethereum, "Base", "Robinhood", Door.aztecNetwork, Door.railgunAccount, Door.tacitAccount]
    }

    /// Those tokens a place on the page takes: one no card could answer is not
    /// offered. The tokens you hold lead, in the order given: what you are paid in is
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

    /// The networks the page's cards name.
    static func networks(_ places: [[Door]]) -> [String] {
        let named = places.flatMap { $0.flatMap(\.answersTo) }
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

extension ReceiveAsk {
    /// What is kept between visits: "USDC|Base".
    var kept: String { "\(token ?? "")|\(network ?? "")" }

    init(kept: String) {
        let parts = kept.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2 else { self.init(); return }
        self.init(token: parts[0].isEmpty ? nil : parts[0], network: parts[1].isEmpty ? nil : parts[1])
    }

    /// What still stands of a pick kept from another visit: all of it while a
    /// card here answers it, the token alone where no card takes it on that
    /// network any more, and nothing where no card takes the token. Receive
    /// never opens with nothing to give.
    func standing(_ places: [[Door]]) -> ReceiveAsk {
        if isEmpty || places.contains(where: answers) { return self }
        let token = ReceiveAsk(token: token, network: nil)
        return !token.isEmpty && places.contains(where: token.answers) ? token : ReceiveAsk()
    }
}
