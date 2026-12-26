import Foundation

extension PrivateBridge {
    /// The ride for a save of `budget` (the dollar's units) leaving from `net`:
    /// the deposit proved for what arrives, Across asked for this message,
    /// the calls checked, and the note kept once the operation is sent.
    static func ride(_ asset: Across.Asset = .dollar, budget: String, from net: Op.Network, account: String,
                     maxFeeBps: Int = Across.maxFeeBps) async throws -> PrivateOnEthereum.Ride {
        guard carries(asset, from: net.chainId) else { throw PrivateOnEthereum.Failure.noPool }
        let proved = try await PrivateOnEthereum.bridgedDeposit(asset, budget: budget)
        guard let message = message(asset, router: proved.router, deposit: proved.data, budget: budget, account: account),
              let url = feesURL(asset, from: net.chainId, amount: budget, account: account, message: message) else {
            throw PrivateOnEthereum.Failure.noPool
        }
        guard let (data, http) = await IngestSupport.sendRequest(URLRequest(url: url), service: "Your account"),
              http.statusCode == 200, let fees = Across.fees(try? JSONSerialization.jsonObject(with: data), from: net.chainId),
              !fees.tooLow else {
            throw YourAccountChain.Failure(message: String(localized: "Across did not answer"))
        }
        let now = Int(Date().timeIntervalSince1970)
        guard let input = input(budget: budget, quotedOutput: fees.outputAmount, maxFeeBps: maxFeeBps),
              fees.fillDeadline > now, fees.fillDeadline <= now + Across.maxDeadlineSeconds,
              let calls = calls(asset, from: net.chainId, input: input, budget: budget, fees: fees, message: message, account: account) else {
            throw YourAccountChain.Failure(message: String(localized: "Across's fee is too high for this amount"))
        }
        var note = proved.note
        note.until = Date(timeIntervalSince1970: TimeInterval(fees.fillDeadline))
        note.from = net.chainId
        return PrivateOnEthereum.Ride(calls: calls.map { ($0.to, SafeABI.hex($0.data), $0.value) }, keep: note,
                                      figure: proved.figure, spends: input, arrives: budget)
    }

    /// What the last crossing cost over its budget, by "<asset>@<chain>":
    /// the next one's first guess, so most prove once.
    @MainActor private static var lastFee: [String: Decimal] = [:]
    /// The first guess of a launch: what Across asked for this message on
    /// 2026-12-23 ($0.47 to $0.53, 0.00031 to 0.00033 ETH).
    private static func firstGuess(_ asset: Across.Asset) -> Decimal { asset == .eth ? 330_000_000_000_000 : 500_000 }

    /// About what a crossing costs, in the token's units.
    @MainActor static func usualFee(_ asset: Across.Asset, from chainId: Int) -> Decimal {
        lastFee["\(asset.rawValue)@\(chainId)"] ?? firstGuess(asset)
    }

    /// **`total` LEAVES, AND NO MORE (2026-12-23).** Make private from Base
    /// or Robinhood: Across's fee comes out of the amount typed, never on
    /// top of it, so Max is all there is. `least` is the pool's smallest
    /// deposit. The deposit is proved for what arrives, so it is proved again
    /// where the fee was not the one guessed, and never a third time.
    @MainActor static func ride(leaving total: String, _ asset: Across.Asset, least: String, from net: Op.Network,
                                account: String) async throws -> PrivateOnEthereum.Ride {
        guard let t = Decimal(string: total), let floor = PrivateBridge.least(least).flatMap({ Decimal(string: $0) }) else { throw PrivateOnEthereum.Failure.noPool }
        let tooLittle = YourAccountChain.Failure(message: String(localized: "Too little to move after Across's fee"))
        var kept: PrivateOnEthereum.Ride?
        for _ in 0..<2 {
            // A tenth over, for a fee that moves before the quote.
            guard let budget = PrivateBridge.arriving(t, fee: usualFee(asset, from: net.chainId), least: floor) else { break }
            let made: PrivateOnEthereum.Ride
            do { made = try await ride(asset, budget: PrivateMoney.plain(budget), from: net, account: account) } catch {
                // The second only saves a little: the first still goes.
                if let kept { return kept }
                throw error
            }
            guard let s = made.spends.flatMap({ Decimal(string: $0) }) else { break }
            let fee = s - budget
            lastFee["\(asset.rawValue)@\(net.chainId)"] = fee
            guard s <= t else { continue }
            kept = made
            if t - s <= fee / 4 { break }
        }
        guard let kept else { throw tooLittle }
        return kept
    }
}
