import Foundation

/// **NEAR INTENTS' 1CLICK MAKES THE DEPOSIT ADDRESS (user, 2026-12-09: "NEAR
/// Intents, no key").** Relay stopped making deposit addresses without a
/// key; 1Click makes them with none, for 0.25% more, and answers through Tor
/// (Relay refused it). A round-up's buy on another network sends exactly
/// its amount to the address 1Click gives for that route, and 1Click
/// delivers the token to the account.
///
/// **THE ANSWER IS CHECKED, AS RELAY'S WAS.** It is refused unless it echoes
/// the route asked for, names the account as the one that gets it and the
/// one any refund goes back to, on the network it was sent from, and gives
/// a sound address. An address is for that quote's amount only, and goes
/// inactive at its deadline (an hour here: the round-up sends at once).
///
/// Pure parts (`chainCode`, `assetID`, `check`) are held by
/// `near-intents-selftest.sh`.
enum NearIntents {
    static let host = "1click.chaindefuser.com"
    private static let service = "Your account"

    /// 1Click's name for each EVM network it bridges.
    static let chainCode: [Int: String] = [
        1: "eth", 8453: "base", 4663: "hood", 42161: "arb", 10: "op", 137: "pol",
        56: "bsc", 43114: "avax", 100: "gnosis", 9745: "plasma", 143: "monad",
        196: "xlayer", 80094: "bera", 534352: "scroll", 2741: "abs",
    ]

    struct Token: Equatable, Sendable {
        let assetId: String
        let blockchain: String
        let contract: String?
    }

    /// The asset 1Click calls `currency` on `chainId`: its token whose
    /// contract matches, or the network's own coin (no contract) for the
    /// zero address. Pure.
    static func assetID(chainId: Int, currency: String, in tokens: [Token]) -> String? {
        guard let code = chainCode[chainId] else { return nil }
        let native = currency.lowercased() == YourAccountSwap.native
        return tokens.first { t in
            t.blockchain == code && (native ? t.contract == nil : t.contract?.lowercased() == currency.lowercased())
        }?.assetId
    }

    static func tokens(_ json: Any?) -> [Token] {
        ((json as? [[String: Any]]) ?? []).compactMap { t in
            guard let id = t["assetId"] as? String, let chain = t["blockchain"] as? String else { return nil }
            return Token(assetId: id, blockchain: chain, contract: t["contractAddress"] as? String)
        }
    }

    /// The quote's own echo of what was asked, and the address: nil when any
    /// of it is not what this phone asked for. Pure.
    static func check(_ json: Any?, origin: String, destination: String, amount: String,
                      account: String) -> (address: String, quote: [String: Any])? {
        guard let o = json as? [String: Any],
              let asked = o["quoteRequest"] as? [String: Any],
              let quote = o["quote"] as? [String: Any],
              let address = quote["depositAddress"] as? String, SafeABI.word(address: address) != nil,
              asked["originAsset"] as? String == origin,
              asked["destinationAsset"] as? String == destination,
              asked["amount"] as? String == amount,
              asked["swapType"] as? String == "EXACT_INPUT",
              asked["recipientType"] as? String == "DESTINATION_CHAIN",
              asked["refundType"] as? String == "ORIGIN_CHAIN",
              WalletWatch.sameAddress(asked["recipient"] as? String ?? "", account),
              WalletWatch.sameAddress(asked["refundTo"] as? String ?? "", account),
              quote["amountIn"] as? String == amount
        else { return nil }
        return (address, quote)
    }

    @MainActor private static var listed: (tokens: [Token], at: Date)?

    @MainActor
    private static func listedTokens() async -> [Token] {
        if let listed, listed.at.timeIntervalSinceNow > -3_600, !listed.tokens.isEmpty { return listed.tokens }
        let (json, status) = await ask("v0/tokens", body: nil)
        let out = status == 200 ? tokens(json) : []
        if !out.isEmpty { listed = (out, .now) }
        return out
    }

    @MainActor
    static func depositAddress(fromChain chainId: Int, currency: String, to target: RoundUps.Target,
                               amount: String, account: String, name: String) async throws -> YourAccountChain.Deposit {
        let tokens = await listedTokens()
        guard !tokens.isEmpty else {
            throw YourAccountChain.Failure(message: String(localized: "NEAR Intents did not answer on \(name)"))
        }
        guard let origin = assetID(chainId: chainId, currency: currency, in: tokens),
              let destination = assetID(chainId: target.chainId, currency: target.address, in: tokens) else {
            throw YourAccountChain.Failure(message: String(localized: "NEAR Intents does not take this route from \(name)"))
        }
        let deadline = ISO8601DateFormatter().string(from: Date().addingTimeInterval(3_600))
        let body: [String: Any] = [
            "dry": false, "swapType": "EXACT_INPUT", "slippageTolerance": 100,
            "originAsset": origin, "depositType": "ORIGIN_CHAIN",
            "destinationAsset": destination, "amount": amount,
            "refundTo": account, "refundType": "ORIGIN_CHAIN",
            "recipient": account, "recipientType": "DESTINATION_CHAIN",
            "deadline": deadline,
        ]
        let (json, status) = await ask("v0/quote", body: body)
        guard status == 200 else {
            if let said = (json as? [String: Any])?["message"] as? String, !said.isEmpty {
                throw YourAccountChain.Failure(message: said, from: "NEAR Intents")
            }
            throw YourAccountChain.Failure(message: String(localized: "NEAR Intents did not answer on \(name)"))
        }
        guard let (address, quote) = check(json, origin: origin, destination: destination, amount: amount, account: account) else {
            throw YourAccountChain.Failure(message: String(localized: "NEAR Intents asked for something other than this swap, so nothing was signed"))
        }
        func usd(_ any: Any?) -> Double? { (any as? String).flatMap(Double.init) ?? (any as? Double) }
        let inUSD = usd(quote["amountInUsd"]), outUSD = usd(quote["amountOutUsd"])
        let fee = inUSD.flatMap { i in outUSD.map { max(0, i - $0) } }
        return YourAccountChain.Deposit(address: EIP55.checksum(address), outUSD: outUSD, feeUSD: fee,
                                        seconds: (quote["timeEstimate"] as? Int) ?? (quote["timeEstimate"] as? Double).map(Int.init))
    }

    private static func ask(_ path: String, body: [String: Any]?) async -> (json: Any?, status: Int) {
        guard let u = URL(string: "https://\(host)/" + path) else { return (nil, 0) }
        var request = URLRequest(url: u)
        if let body, let payload = try? JSONSerialization.data(withJSONObject: body) {
            request.httpMethod = "POST"
            request.httpBody = payload
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        request.timeoutInterval = 30
        guard let (data, http) = await IngestSupport.sendRequest(request, service: service) else { return (nil, 0) }
        return (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed), http.statusCode)
    }
}
