import Foundation

/// The rules a private send is held to, with no engine, network or store in
/// them, so `private-away-selftest.sh` compiles this file alone.

/// The relayer's fee, held: never half of what is sent, never half again the
/// first quote, never three times the fee the page showed.
///
/// **THE FEE IS IN THE POOL'S SHARES AND THE AMOUNT IS IN THE TOKEN.** Shares
/// have 18 places and USDC six, so comparing them as they came refused every
/// private USDC and USDT send. The amount is brought to the shares' places
/// here. It is the amount the person asked for, never the relayer's own
/// `amountSent`: a relayer that names its fee could name that too.
enum RelayFeeRule {
    /// An amount off the wire: hex with its 0x, decimal without, as the
    /// relayer writes a transfer's fee. Anything else reads as more than any
    /// bound, so it is refused.
    static func units(_ amount: String) -> Double {
        if amount.lowercased().hasPrefix("0x") {
            let digits = amount.dropFirst(2)
            guard !digits.isEmpty, digits.allSatisfy(\.isHexDigit) else { return .infinity }
            return digits.reduce(0.0) { $0 * 16 + Double($1.hexDigitValue ?? 0) }
        }
        guard !amount.isEmpty, amount.allSatisfy({ "0123456789".contains($0) }) else { return .infinity }
        return Double(amount) ?? .infinity
    }

    /// `shown`: the fee on the page, in the token as `amount` is. A relayer
    /// could name a small one there and another at the send. Three times it
    /// leaves room for what is honest: the page asks for one note's fee and five
    /// cost 1.7 times that, and gas moves while the proof is made.
    static func holds(fee: Double, first: Double, amount: Double, shown: Double? = nil, tokenDecimals: Int, shareDecimals: Int) -> Bool {
        let scale = pow(10, Double(shareDecimals - tokenDecimals))
        return fee <= amount * scale / 2 && fee <= first * 1.5 && shown.map { fee <= $0 * scale * 3 } != false
    }

    /// Whether the fee is over half of the amount: the part of `holds` the page
    /// can say before the hold, and the refusal says by its own name.
    static func overHalf(fee: Double, amount: Double, tokenDecimals: Int, shareDecimals: Int) -> Bool {
        fee * 2 > amount * pow(10, Double(shareDecimals - tokenDecimals))
    }

    /// The least a send may be at `fee`, both in the token's base units.
    static func least(fee: Decimal) -> Decimal { fee * 2 }

    /// Whether a send that is not Max pays out what was asked for. `out` is the
    /// router's own quote for the recipient, in the token as `amount` is. The
    /// two come from two reads of a rate that only rises, and a node a few
    /// blocks behind answers the second a hair or one unit short: so a
    /// thousandth and a unit are let go. An `out` nobody can read pays nothing.
    static func pays(out: Double, amount: Double) -> Bool {
        out.isFinite && out + 1 >= amount * 0.999
    }

    /// The most gas a relay is priced for. The relayer charges 1.4 million for
    /// one note and 2.4 million for the five it takes at most.
    static let relayGas = 4_000_000.0

    /// What the relayer adds to Ethereum's base fee, whatever the node's own
    /// tip: a tenth of a gwei, in wei. It is most of the price when gas is cheap.
    static let relayTip = 100_000_000.0

    /// The same for a move's gas: a few cents of ETH sent to a one-time
    /// address, always less than the fee to send it, so half of the amount
    /// says nothing. Held instead to twice the quote the move was priced on
    /// (more notes cost more than the one it asked about), and to a relay's
    /// gas at the node's own price and the relayer's tip, which no relayer names.
    static func holdsGas(fee: Double, first: Double, quoted: Double, maxFee: Double) -> Bool {
        fee > 0 && fee <= quoted * 2 && fee <= first * 1.5 && fee <= relayGas * (maxFee + relayTip)
    }
}

/// A private send to Base or Robinhood that is under way: money withdrawn (or
/// handed to the relayer to be) to a one-time sender, not yet deposited.
struct PrivateAwayPending: Codable, Equatable {
    let index: UInt32
    let address: String
    let root: String
    let chainId: Int
    let payee: String
    /// The withdrawal's transaction; empty while the relayer's answer is not known.
    var withdrawal: String
    /// "USDC" for a dollar send; nil for ETH.
    var symbol: String? = nil
    /// A dollar send's gas, withdrawn in ETH beside it; nil while not known.
    var gasWithdrawal: String? = nil
    /// Base units of the token handed to the relayer; nil while none was.
    var amount: String? = nil
    /// When the token's withdrawal, and the gas's, were handed to the relayer.
    var handedAt: Date? = nil
    var gasHandedAt: Date? = nil
    /// The Across deposit, once signed.
    var deposit: String? = nil

    var token: String { symbol ?? "ETH" }

    func pays(_ to: String, on chain: Int) -> Bool { chainId == chain && payee.lowercased() == to.lowercased() }

    /// What a leg needs next.
    enum Step: Equatable { case follow(String), wait, ready, withdraw }

    /// How long a withdrawal whose answer was lost is waited for before it
    /// may be asked again. The relayer's fee quote is long dead by then.
    static let patience: TimeInterval = 30 * 60

    /// A lost answer is never taken for "nothing went": the sender's own
    /// balance says, and until `patience` is up an empty one means wait.
    static func step(hash: String?, handedAt: Date?, held: String, now: Date) -> Step {
        if let hash, !hash.isEmpty { return .follow(hash) }
        if held != "0" { return .ready }
        guard let handedAt else { return .withdraw }
        return now.timeIntervalSince(handedAt) < patience ? .wait : .withdraw
    }

    /// What the sender deposits: what it holds, and never more than this send
    /// took out, so money there for another reason is not paid to this payee.
    static func capped(_ held: String, at amount: String?) -> String {
        guard let amount, let h = Decimal(string: held), let a = Decimal(string: amount) else { return held }
        return h <= a ? held : amount
    }

    /// The one record kept before there was a list. Its dollar send wrote the
    /// gas's transaction as the withdrawal until the dollars had left.
    static func migrated(_ old: PrivateAwayPending) -> PrivateAwayPending {
        guard old.symbol == "USDC", old.gasWithdrawal == nil, old.amount == nil else { return old }
        var new = old
        new.gasWithdrawal = old.withdrawal
        new.withdrawal = ""
        return new
    }

    /// Whether a sender Across may still refund can be forgotten: its time is
    /// up and both of its balances were read as empty. An unread one stays.
    static func forgets(until: Date, now: Date, weth: String?, usdc: String?) -> Bool {
        until < now && weth == "0" && usdc == "0"
    }
}
