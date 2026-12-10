import Foundation

/// **A SWAP'S QUOTE, CHECKED AGAINST A PRICE NO NODE GAVE (improve spec
/// 2026-12-10 item 17).** A swap's minimum is the pools' own answer less the
/// slippage, and on Base and Robinhood that answer comes from one node no
/// proof checks (Helios proves Ethereum only). A node that lied about the
/// pools would set a minimum a sandwich could fill. So, before signing, the
/// pools' price is compared with DeFiLlama's for the same two tokens:
///
/// - The pools' price is the rate a sliver of the amount gets (the impact
///   probe, prd §1682), so this swap's own size, already said as "Moves the
///   price N%", is not counted twice; with no sliver, the swap's own rate.
/// - Allowed: the route's pool fees (1% a hop where a fee is unread or
///   dynamic) plus `warnsPast`. Past that it is said in Move's foot; past
///   `refusesPast` it is refused before Face ID.
/// - **Never blocks without a price.** A token DeFiLlama does not price, or
///   prices under its confidence floor, is `unchecked`, and the swap goes on
///   as before.
///
/// Pure, Foundation only: `swap-price-check-selftest.sh`.
enum SwapPriceCheck {
    enum Verdict: Equatable {
        /// No independent price for one side: nothing is said or blocked.
        case unchecked
        case fine
        /// The pools pay this fraction under the market, past the allowance.
        case warn(Double)
        case refuse(Double)
    }

    /// Past fees, what is said.
    static let warnsPast = 0.03
    /// Past fees, what is refused.
    static let refusesPast = 0.10
    /// A hop whose fee is unread, or a v4 pool's dynamic flag, counts this.
    static let unknownHopFee = 0.01

    /// The fraction the route's fees take: each hop's millionths, compounded.
    static func feeFraction(_ fees: [Int], hops: Int) -> Double {
        var kept = 1.0
        for i in 0..<max(hops, fees.count) {
            let fee = i < fees.count ? fees[i] : -1
            let part = (fee >= 0 && fee < 1_000_000 && fee <= 100_000) ? Double(fee) / 1_000_000 : unknownHopFee
            kept *= 1 - part
        }
        return 1 - kept
    }

    /// How far under the market the pools pay, as a fraction: one less the
    /// pools' rate over the market's, both in whole tokens. Negative when the
    /// pools pay more. Nil when any figure is missing or not positive.
    static func shortfall(sold: String, bought: String, sellDecimals: Int, buyDecimals: Int,
                          sellUSD: Double?, buyUSD: Double?) -> Double? {
        guard let sellUSD, let buyUSD, sellUSD > 0, buyUSD > 0, sellUSD.isFinite, buyUSD.isFinite,
              let s = Double(sold), let b = Double(bought), s > 0, b > 0 else { return nil }
        let poolRate = (b / pow(10, Double(buyDecimals))) / (s / pow(10, Double(sellDecimals)))
        let marketRate = sellUSD / buyUSD
        guard poolRate.isFinite, marketRate.isFinite, marketRate > 0 else { return nil }
        return 1 - poolRate / marketRate
    }

    static func verdict(shortfall: Double?, fees: Double) -> Verdict {
        guard let shortfall, shortfall.isFinite else { return .unchecked }
        if shortfall > fees + refusesPast { return .refuse(shortfall) }
        if shortfall > fees + warnsPast { return .warn(shortfall) }
        return .fine
    }

    /// "Pays 7.2% under the market price", whole from 10%; nil unless a warning.
    static func words(_ verdict: Verdict) -> String? {
        guard case .warn(let off) = verdict else { return nil }
        return String(localized: "Pays \(figure(off))% under the market price")
    }

    /// The refusal's words, for a `Failure`.
    static func refusal(_ off: Double, network: String) -> String {
        String(localized: "\(network)'s pools pay \(figure(off))% under the market price, so this swap was not written")
    }

    private static func figure(_ off: Double) -> String {
        let percent = off * 100
        return percent.formatted(.number.precision(.fractionLength(percent < 10 ? 1 : 0)))
    }
}
