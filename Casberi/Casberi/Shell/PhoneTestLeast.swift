#if DEBUG || TESTS
import Foundation

/// **THE LEAST EACH TEST CAN MOVE, READ WHEN THE LIST OPENS.** A place's fee
/// follows Ethereum's gas: Starfish took $0.25 one week and $3.05 the next, so
/// an amount written down is money wasted in a cheap week and a refusal in a
/// dear one. Each figure is the place's own minimum, or its fee and a dime,
/// with a little over for a fee that moves before the hold. The figures below
/// stand where nothing was read, and for a run on pretend money, whose checks
/// (`scripts/money-forks-check.sh`) name them.
@MainActor
@Observable
final class PhoneTestLeast {
    static let shared = PhoneTestLeast()

    /// ETH on Base sold for USDC on Ethereum.
    private(set) var across = 0.0035
    private(set) var starfishIn = 0.9
    private(set) var starfishLink = 0.9
    private(set) var starfishAs = 5.0
    private(set) var starfishSwap = 5.0
    private(set) var starfishTAC = 10.0
    private(set) var pools = 0.0042
    private(set) var poolsFromBase = 0.005
    private(set) var poolsLink = 0.0035
    private(set) var poolsOut = 0.0011
    private(set) var poolsSwap = 0.0007
    private(set) var poolsAway = 0.0015
    /// The Tide Pool's two fees, and ten of its relay's tip, which may be a
    /// tenth of what comes out at most. Each follows gas.
    private(set) var tide = 0.0034
    /// Dollars: every Railgun row below it, fees and all.
    private(set) var railgun = 0.4
    /// What Starfish takes now, in DAI, in and out.
    private(set) var starfishFees: (in: Double, out: Double)?
    private(set) var poolsFee: Double?
    private(set) var acrossFee: Double?

    /// What no server answered for, by place; the rest is today's. Nil until asked.
    private(set) var unread: [String]?

    @ObservationIgnored private var readAt: Date?
    @ObservationIgnored private var reading: Task<Void, Never>?

    private static var pretend: Bool {
        #if targetEnvironment(simulator)
        UserDefaults.standard.bool(forKey: "moneyForks") || UserDefaults.standard.bool(forKey: "moneyRehearse")
        #else
        false
        #endif
    }

    /// Once in two minutes at most; a second caller waits for the first.
    func read() async {
        guard !Self.pretend, !DemoMode.isActive else { return }
        if let reading { return await reading.value }
        if let readAt, Date.now.timeIntervalSince(readAt) < 120 { return }
        let task = Task { await readNow() }
        reading = task
        await task.value
        reading = nil
    }

    /// While the list is up: asked again until every place has answered. Tor
    /// can take a minute to find its way after a launch.
    func keepReading() async {
        while !Task.isCancelled {
            await read()
            guard !Self.pretend, !DemoMode.isActive, unread?.isEmpty != true else { return }
            try? await Task.sleep(for: .seconds(8))
        }
    }

    /// For the list's head: whether the amounts under it are today's.
    var words: String {
        if Self.pretend { return "Amounts as the nightly uses them" }
        guard let unread else { return "Reading today's least amounts…" }
        return unread.isEmpty ? "Each amount is the least that goes through now"
            : "Not read yet, so these may be off: " + unread.joined(separator: ", ")
    }

    private func readNow() async {
        async let gasRead = RailgunPocket.gasPriceWei()
        async let priceRead = DefiLlamaPrices.prices(coingeckoIDs: ["ethereum"])
        async let termsRead: Void = TacitStarfish.shared.readTerms()
        async let crossing = Self.acrossKeeps()
        async let relay = Self.relayFee()
        let gas = await gasRead.map { NSDecimalNumber(decimal: $0).doubleValue / 1e18 }
        let eth = await priceRead["ethereum"].flatMap { $0 > 0 ? $0 : nil }
        await termsRead
        let keeps = await crossing, fee = await relay

        if let t = TacitStarfish.shared.terms, let paidIn = t.fee["DAI"], let paidOut = t.spend["DAI"] {
            starfishFees = (paidIn, paidOut)
            // Enough to take a dime out again, both fees paid.
            starfishIn = Self.up((paidIn + paidOut) * 1.06 + 0.15, 1)
            // A link must hold three fees (`TacitStarfish`), since claiming it pays one.
            starfishLink = Self.up(paidOut * 3.1, 1)
            // The relay's swap costs about a sixth of Starfish's fee.
            starfishAs = Self.up(max(1, paidOut * 0.6), 1)
            // What is bought must stand over the 0.0022 ETH the engine calls dust.
            if let eth { starfishSwap = Self.up(0.0023 * eth + paidOut * 0.16, 1) }
            if let a = t.fee["TAC"], let b = t.spend["TAC"] { starfishTAC = Self.up((a + b) * 1.06 + 0.2, 1) }
        }
        if let fee {
            poolsFee = fee
            // A send is refused when its fee is over half of it
            // (`RelayFeeRule.holds`), and gas moves while it proves.
            poolsOut = Self.up(fee * 2.4, 4)
            poolsSwap = Self.up(fee * 1.4, 4)
            // The withdrawal's fee, the deposit's gas, and the least Across carries.
            if let gas { poolsAway = Self.up(max(fee * 2.4, fee * 1.25 + gas * 200_000 * 1.5 + 0.00035), 4) }
        }
        pools = 0.0041
        if let gas { tide = Self.up(gas * 13_500_000, 4) }
        // Casberi refuses a bridge that could keep over 5%, and allows for half
        // as much again as its fee (`PrivateBridge.input`): thirty fees at least.
        if let gas {
            let fee = max(gas * 2_500_000, 0.0001)
            poolsFromBase = Self.up(max(0.0041, fee * 30) + fee * 1.5, 4)
        }
        if let eth {
            poolsLink = Self.up((ClaimLink.leastUSD + 0.05) / eth, 4)
            if let keeps {
                acrossFee = keeps.fee
                // Casberi refuses a fee over 5% (`YourAccountAcross.maxFeeBps`).
                across = Self.up(max(keeps.least, keeps.fee * 20) * 1.1 / eth, 4)
            }
            // A broadcaster is paid about 1.5M gas for a send, twice that for a swap.
            if let gas { railgun = Self.up(0.4 + gas * 1_500_000 * 1.05 * eth * 5, 1) }
        }
        unread = [(eth == nil, "ETH's price"), (gas == nil, "gas"), (starfishFees == nil, "Starfish"), (poolsFee == nil, "Privacy Pools"),
                  (acrossFee == nil, "Across")].filter(\.0).map(\.1)
        if unread?.isEmpty == true { readAt = .now }
        NSLog("phoneTests| least | unread %@ | across %g | starfish in %g link %g as %g swap %g tac %g | pools %g base %g link %g out %g swap %g away %g | railgun $%g",
              unread?.joined(separator: ", ") ?? "-", across, starfishIn, starfishLink, starfishAs, starfishSwap, starfishTAC, pools, poolsFromBase, poolsLink, poolsOut, poolsSwap, poolsAway, railgun)
    }

    /// Across's fee on 2 USDC from Base to Ethereum, which is its gas whatever
    /// the amount, and the least it carries. Dollars.
    private static func acrossKeeps() async -> (fee: Double, least: Double)? {
        guard let account = YourAccountKey.address,
              let f = try? await YourAccountChain.acrossFees(.dollar, from: YourAccountOp.base, to: YourAccountOp.ethereum,
                                                             amount: "2000000", account: account),
              let out = Double(f.outputAmount), out > 0, out < 2_000_000 else { return nil }
        return ((2_000_000 - out) / 1e6, (f.minDeposit.flatMap(Double.init) ?? 500_000) / 1e6)
    }

    /// The Privacy Pools relayer's fee for a send that leaves change, in ETH.
    private static func relayFee() async -> Double? {
        let network = PrivacyNetwork.ethereum
        guard let pool = network.yield.first(where: \.native),
              let wei = await PrivateMove.relayerFee(pool, network: network, inputs: 1, outputs: 2), let n = Double(wei), n > 0 else { return nil }
        return n / 1e18
    }

    /// Why the real-money run leaves a test alone: its amount was not read, or
    /// is past the most that run may move, whatever a fee has done since.
    func refusal(_ id: String) -> String? {
        let most: [String: (now: Double, most: Double)] = [
            "swap-across": (across, 0.002), "pools-eth": (pools, 0.005), "pools-base": (poolsFromBase, 0.007),
            "pools-send": (poolsOut, 0.002), "pools-swap": (poolsSwap, 0.002), "pools-away": (poolsAway, 0.003), "rail-in": (railgun, 6), "tide-in": (tide, 0.006),
        ]
        guard let m = most[id] else { return nil }
        if Self.pretend { return nil }
        if unread?.isEmpty != true { return "today's amounts were not read" }
        return m.now > m.most ? "it would move \(m.now), past the run's most of \(m.most)" : nil
    }

    /// Rounded up, to so many places.
    static func up(_ n: Double, _ places: Int) -> Double {
        let p = pow(10, Double(places))
        return (n * p - 1e-9).rounded(.up) / p
    }
}
#endif
