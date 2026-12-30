import Foundation

/// **WHAT YOU ASK RECEIVE.** Someone being paid has two things to settle
/// before an address is worth copying: who is paying, and in what. Asked
/// either, Receive's cards answer by staying lit: a place with an address that
/// fits everything asked. Nothing is ranked and nothing leaves, so a dark card
/// still opens and says why. Reading every place's lines to find the one that
/// takes USDC from an exchange was the work this does.
///
/// The answers are each address's own facts (`Door`), which Receive's Takes
/// lines are written from too (`ReceiveWords.facts`), so a card is never lit
/// for something its lines deny.
struct ReceiveAsk: Equatable, Sendable {
    /// Whoever pays is on any wallet or an exchange, not inside the place.
    var anyWallet = false
    /// The token you are paid in, by symbol; nil while none is asked.
    var token: String?

    var isEmpty: Bool { !anyWallet && token == nil }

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

    /// One address of a place: who can pay it and what it takes.
    struct Door: Equatable, Sendable {
        let anyWallet: Bool
        let takes: Takes

        static let `public` = Door(anyWallet: true, takes: .any)
        static let railgun = Door(anyWallet: false, takes: .ethereum)
        // On Aztec it is WETH.
        static let aztec = Door(anyWallet: false, takes: .tokens(["USDC", "WETH"]))
        static let tacit = Door(anyWallet: false, takes: .tokens(["TAC"]))
        static let tacitETH = Door(anyWallet: false, takes: .tokens(["ETH"]))
        static let tacitDeposit = Door(anyWallet: true, takes: .tokens(["ETH"]))
        static let starfish = Door(anyWallet: false, takes: .tokens(["ETH", "TAC", "DAI", "wstETH"]))

        /// An address any wallet can pay: Privacy Pools' one-time address, or
        /// the one Starfish makes for a token.
        static func open(_ symbols: [String]) -> Door { Door(anyWallet: true, takes: .tokens(symbols)) }
    }

    /// Whether a place with these addresses answers everything asked: one
    /// address must fit all of it, never one for the payer and another for
    /// the token.
    func answers(_ doors: [Door]) -> Bool {
        isEmpty || doors.contains { door in
            (!anyWallet || door.anyWallet) && (token.map(door.takes.has) ?? true)
        }
    }

    /// The tokens Paid in can ask, in this order: what people are paid in.
    static let tokens = ["ETH", "USDC", "USDT", "DAI", "TAC"]

    /// Those of them a place on the page names or takes: a mark no card could
    /// answer is not offered.
    static func offered(_ places: [[Door]]) -> [String] {
        tokens.filter { symbol in places.contains { ReceiveAsk(token: symbol).answers($0) } }
    }
}
