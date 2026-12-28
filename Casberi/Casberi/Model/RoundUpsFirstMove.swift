import Foundation
import Observation
import SwiftData

/// `RoundUpsFirst` over the chain and this phone's storage: whether the
/// account still needs a first move, what it has to hold, where a crossing
/// stands, and the Face ID that finishes it.
@MainActor @Observable
final class RoundUpsFirstMove {
    static let shared = RoundUpsFirstMove()
    private typealias Chain = YourAccountChain

    private(set) var crossing: RoundUpsFirst.Crossing?
    /// The crossed USDC is on Ethereum: Needs you offers the finish.
    private(set) var ready = false
    private(set) var finishing = false
    /// What the first move must hold, read live; nil unread or too dear.
    private(set) var target: String?
    /// Accounts known registered. Registration is never undone, so a yes is
    /// kept; a no is asked again.
    private(set) var registered: Set<String>
    /// Accounts the keystore said no for, this launch.
    private(set) var unregistered: Set<String> = []
    @ObservationIgnored private var readAt = Date.distantPast
    @ObservationIgnored private var checking = false

    private static let crossingKey = "yourAccount.roundUps.first.v1"
    private static let registeredKey = "yourAccount.roundUps.registered.v1"

    private init() {
        crossing = UserDefaults.standard.data(forKey: Self.crossingKey)
            .flatMap { try? JSONDecoder().decode(RoundUpsFirst.Crossing.self, from: $0) }
        registered = UserDefaults.standard.data(forKey: Self.registeredKey)
            .flatMap { try? JSONDecoder().decode(Set<String>.self, from: $0) } ?? []
    }

    // MARK: - Whether it is the first

    /// What the pool asks of the next move: its own minimum for an account
    /// registered there, the first move's target for one that is not. nil
    /// while unread, and while a first move is still crossing: nothing moves.
    static var minimum: String? {
        let pool = PrivateMoneyStore.shared.roundUpsMinimum
        guard !YourAccountDemo.isOn, let me = YourAccountKey.address?.lowercased() else { return pool }
        if shared.crossing != nil { return nil }
        if shared.registered.contains(me) { return pool.flatMap(PrivateBridge.least) }
        return shared.unregistered.contains(me) ? shared.target : nil
    }

    /// The figure Round-ups is counted toward, for words.
    static var shownMinimum: String? {
        shared.crossing.map(\.output) ?? minimum
    }

    /// Whether `account` is registered, off the keystore; nil unread.
    func isRegistered(_ account: String) async -> Bool? {
        let me = account.lowercased()
        if registered.contains(me) { return true }
        guard let yes = await PrivateOnEthereum.hasPrivateAccount(account, on: .ethereum) else { return nil }
        if yes { keepRegistered(me) } else { unregistered.insert(me) }
        return yes
    }

    private func keepRegistered(_ me: String) {
        registered.insert(me)
        unregistered.remove(me)
        if let data = try? JSONEncoder().encode(registered) { DefaultsWrite.set(data, forKey: Self.registeredKey) }
    }

    /// Ethereum's fee for the second half, in USDC units: none where the
    /// account has the ETH for it there.
    private static func fee(_ account: String) async -> String? {
        let net = YourAccountOp.ethereum
        async let priced = try? Chain.gasPrice(on: net)
        async let dollars = Chain.exchangePrice(net, YourAccountOp.eth)
        async let eth = Chain.balance(net, YourAccountOp.eth, of: account)
        guard let gas = await priced, let usd = await dollars, let held = await eth else { return nil }
        let wei = Decimal(RoundUpsFirst.gasUnits) * Decimal(gas.maxFee)
        if (Decimal(string: held) ?? 0) >= wei { return "0" }
        return RoundUpsFirst.reserve(maxFeePerGas: gas.maxFee, ethPrice: usd)
    }

    /// Whether the next move is the first, and what it needs. Asked with the
    /// pool's minimum, at most once a minute.
    func read() async {
        guard RoundUps.setting.on, !YourAccountDemo.isOn, !DemoMode.isActive, let account = YourAccountKey.address,
              Date.now.timeIntervalSince(readAt) > 60 else { return }
        readAt = .now
        guard await isRegistered(account) == false else { return }
        let fee = await Self.fee(account)
        target = RoundUpsFirst.target(poolMinimum: PrivateMoneyStore.shared.roundUpsMinimum, reserve: fee)
        privateLog("roundUpsFirst| not registered | fee %@ | target %@", fee ?? "-", target ?? "-")
    }

    /// The page's sentence while the first move is between its halves.
    var words: String? {
        guard crossing != nil else { return nil }
        if crossing?.sent != nil, !ready { return String(localized: "Moving to Privacy Pools…") }
        return ready ? String(localized: "On Ethereum. One Face ID moves it private.")
            : String(localized: "Going to Ethereum. Then one Face ID moves it private.")
    }

    // MARK: - The first half

    /// Across's two calls on Base paying `input` of USDC to the account's
    /// own address on Ethereum, checked as every crossing is.
    static func cross(_ input: String, account: String) async throws -> (calls: RoundUpsPot.Calls, crossing: RoundUpsFirst.Crossing) {
        typealias Across = YourAccountAcross
        let base = YourAccountOp.base, ethereum = YourAccountOp.ethereum
        let fees = try await Chain.acrossFees(.dollar, from: base, to: ethereum, amount: input, account: account)
        let leg = Across.Leg(asset: .dollar, from: base.chainId, to: ethereum.chainId, toName: ethereum.name,
                             inputAmount: input, outputAmount: fees.outputAmount, seconds: fees.seconds, fillDeadline: fees.fillDeadline)
        guard !fees.tooLow, let calls = Across.calls(leg, fees: fees, account: account),
              Across.checked(calls, leg: leg, account: account, now: Int(Date().timeIntervalSince1970)) != nil else {
            throw Chain.Failure(message: String(localized: "Across's fee is too high for this amount"))
        }
        let crossing = RoundUpsFirst.Crossing(account: account, input: input, output: leg.outputAmount, at: .now)
        // Enough must arrive for the deposit, at what Ethereum asks now.
        guard let fee = await fee(account),
              RoundUpsFirst.budget(crossing, held: crossing.output, reserve: fee,
                                   poolMinimum: await PrivateMoneyStore.shared.roundUpsMinimum) != nil else {
            throw Chain.Failure(message: String(localized: "Ethereum's fee is too high right now"))
        }
        return (calls.map { ($0.to, SafeABI.hex($0.data), $0.value) }, crossing)
    }

    /// The first half went: kept, and looked for on Ethereum while it crosses.
    func began(_ c: RoundUpsFirst.Crossing) {
        keep(c)
        ready = false
        privateLog("roundUpsFirst| crossing | %@ leaves, %@ arrives", c.input, c.output)
        Task {
            for _ in 0..<12 where crossing != nil && !ready {
                try? await Task.sleep(for: .seconds(10))
                await check()
            }
        }
    }

    /// Where the crossing stands now, read off Ethereum.
    func check() async {
        guard !checking, !finishing, let c = crossing, !DemoMode.isActive,
              WalletWatch.sameAddress(c.account, YourAccountKey.address ?? "") else { return }
        checking = true
        defer { checking = false }
        let net = YourAccountOp.ethereum
        guard let held = await Chain.balance(net, YourAccountOp.dollar(on: net), of: c.account), crossing == c else { return }
        switch RoundUpsFirst.stand(c, held: held, now: .now) {
        case .coming: break
        case .ready:
            if !c.arrived { var seen = c; seen.arrived = true; keep(seen) }
            ready = !c.inFlight(.now)
        case .gone:
            privateLog("roundUpsFirst| gone from Ethereum | %@ | %@", c.output, c.sent == nil ? "spent" : "deposited")
            if c.sent != nil { saved(c.output) } else { keep(nil) }
        case .gaveBack:
            // Never left Aave (its operation failed), it is Round-ups still;
            // refunded, it is the account's USDC on Base, owed to the next send.
            guard let there = await RoundUpsPot.aBalance(c.account), crossing == c else { return }
            let whole = RoundUpsPot.sum(RoundUpsPot.pot, c.input)
            if YourAccountOp.atMost(whole, there) { RoundUpsPot.pot = whole }
            else { RoundUpsPot.owed = RoundUpsPot.sum(RoundUpsPot.owed, c.input) }
            privateLog("roundUpsFirst| did not arrive | %@ counted again", c.input)
            keep(nil)
        }
        SpendingReading.shared.rereadRoundUps()
    }

    // MARK: - The second half

    /// One Face ID: the registration and the deposit, in one transaction on
    /// Ethereum, simulated first. Throws in words; what crossed stays the
    /// account's USDC there and can be finished later.
    func finish(context: ModelContext?) async throws {
        guard !finishing, let c = crossing else { return }
        finishing = true
        defer { finishing = false }
        let net = YourAccountOp.ethereum, dollar = YourAccountOp.dollar(on: net)
        guard let pool = PrivacyNetwork.ethereum.yield.first(where: { !$0.native }),
              WalletWatch.sameAddress(c.account, YourAccountKey.address ?? "") else { throw PrivateOnEthereum.Failure.noPool }
        if PrivateMoneyStore.shared.roundUpsMinimum == nil { await PrivateMoneyStore.shared.readYield(force: true, including: .ethereum) }
        async let holds = Chain.balance(net, dollar, of: c.account)
        async let costs = Self.fee(c.account)
        guard let held = await holds, let fee = await costs else {
            throw Chain.Failure(message: String(localized: "\(net.name) did not answer"))
        }
        guard let budget = RoundUpsFirst.budget(c, held: held, reserve: fee, poolMinimum: PrivateMoneyStore.shared.roundUpsMinimum) else {
            throw Chain.Failure(message: String(localized: "Ethereum's fee is too high right now"))
        }
        let made = try await PrivateOnEthereum.deposit(token: pool.underlying, budget: budget, context: context,
                                                       roundUps: true, stage: { _ in })
        if made.pending {
            // It may still fail: the crossing is kept until the USDC leaves.
            var out = c
            out.arrived = true
            out.sent = .now
            keep(out)
            ready = false
        } else {
            keepRegistered(c.account.lowercased())
            saved(budget)
        }
        privateLog("roundUpsFirst| deposited | %@ of %@ | %@", budget, c.output, made.tx ?? "not yet seen")
        Task { await PrivateMoneyStore.shared.refresh(force: true) }
    }

    /// The first move is private: the page stamps it Saved, and the list
    /// keeps only the change that came after it.
    private func saved(_ units: String) {
        keep(nil)
        RoundUpsPot.savedUnseen = units
        RoundUpsPot.stayed = nil
        RoundUpsLedger.moved(leaving: RoundUpsPot.dollars(RoundUpsPot.sum(RoundUpsPot.pot, RoundUpsPot.owed)))
        SpendingReading.shared.rereadRoundUps()
    }

    private func keep(_ c: RoundUpsFirst.Crossing?) {
        crossing = c
        if c == nil { ready = false }
        if let c, let data = try? JSONEncoder().encode(c) { DefaultsWrite.set(data, forKey: Self.crossingKey) }
        else { DefaultsWrite.remove(Self.crossingKey) }
    }

    #if DEBUG
    /// `-roundUpsFirstSample coming|ready`: the crossing drawn, nothing sent.
    func sample(_ word: String) {
        crossing = .init(account: YourAccountKey.address ?? "", input: "11020000", output: "11002000", at: .now, arrived: word == "ready")
        ready = word == "ready"
    }
    #endif
}
