import Foundation

/// **MOVE IS READ BEFORE IT OPENS (user: "it takes a few seconds
/// to read which tokens i have … on fresh boot").** Opening the Wallet, or
/// the app coming back, starts what Move would ask the moment it opens:
/// what your account holds on every network, and what the account is
/// there (`YourAccountChain.readAhead`). Move then joins those reads, or
/// takes a holdings reading under `holdingsLife` old, instead of starting
/// cold, and Tor's circuits are already open.
@MainActor
enum MoveWarm {
    typealias Op = YourAccountOp

    /// One warm-up a minute at most, however often the Wallet is opened.
    private static var last: Date?
    static let every: TimeInterval = 60

    static func start() {
        // In the demo your own account stands aside, so nothing of
        // it is read: a phone that holds an account and still shows the
        // demo warmed the real one on every launch.
        guard !YourAccountDemo.isOn, let account = YourAccountKey.address else { return }
        if let last, Date().timeIntervalSince(last) < every { return }
        last = Date()
        for net in Op.networks {
            Task { _ = await YourAccountTokens.readShared(account, on: net) }
            Task { await YourAccountChain.readAhead(account, on: net) }
        }
        // Your Aztec account's engine too: Move's Aztec line,
        // the row and the browser no longer wait out a cold start.
        AztecAccountStore.shared.warm()
        // Your Railgun wallet's sync too.
        RailgunHoldings.shared.warm()
        // Round-ups' move rides the payment itself where Base asks for the
        // co-signer, inside its ten seconds: Privacy Pools is opened ahead,
        // only when the next send could be the one that moves it.
        if RoundUps.setting.on,
           RoundUpsPot.dollars(RoundUpsPot.sum(RoundUpsPot.pot, RoundUpsPot.owed)) + Double(RoundUps.setting.step) >= RoundUpsPot.dollars(RoundUpsPot.moveFloor) {
            Task {
                guard ((try? await YourAccountChain.knownThreshold(Op.base, account)) ?? 1) >= 2 else { return }
                await PrivateOnEthereum.prewarm()
            }
        }
        // Privacy Pools' send circuits, once you hold private money there:
        // a private send then proves from this phone's copy.
        Task.detached(priority: .utility) {
            guard !(await PrivateMoneyStore.shared.walletHolding()).isEmpty else { return }
            await PrivacyArtifactStore.shared.prefetchSend(chainId: PrivacyNetwork.ethereum.chainId)
        }
    }
}

extension YourAccountTokens {
    /// How old a warm-up's holdings reading may be and still open Move.
    /// Move reads again whenever money may have arrived (back from Receive,
    /// the app coming back), and a send reads its own balances at the tap.
    static let holdingsLife: TimeInterval = 30

    private actor Shared {
        static let shared = Shared()
        private var kept: [String: (at: Date, held: [Held])] = [:]
        private var reading: [String: Task<[Held]?, Never>] = [:]

        /// The reading, and when it was read off the network.
        func read(_ key: String, _ fresh: @escaping @Sendable () async -> [Held]?) async -> (held: [Held]?, at: Date) {
            if let k = kept[key], Date().timeIntervalSince(k.at) < YourAccountTokens.holdingsLife { return (k.held, k.at) }
            let task: Task<[Held]?, Never>
            if let running = reading[key] {
                task = running
            } else {
                task = Task { await fresh() }
                reading[key] = task
            }
            let held = await task.value
            let at = Date()
            if reading[key] == task {
                reading[key] = nil
                if let held { kept[key] = (at, held) }
            }
            return (held, at)
        }

        func forget() { kept = [:]; reading = [:] }
    }

    /// **THE WARM READING, WHERE A VIEW CAN TAKE IT AT ONCE (user,
    /// 2026-12-01, of Move opening: "its jittery").** `Shared` is an actor,
    /// so even a reading already in hand reached Move a hop at a time: the
    /// tokens, then the read's end, then the list, each a redraw of the
    /// whole page while the sheet was still rising (measured: six in the
    /// first 200 ms). This is the same reading on the main actor, under the
    /// same `holdingsLife`, for Move to take whole in one write.
    /// `generation` is what `forgetShared` turns: a read begun before a
    /// send never lands here after it.
    @MainActor private static var warm: [String: (at: Date, held: [Held])] = [:]
    @MainActor private static var generation = 0
    /// Your own last move, going out or settling. Ethereum's balances are
    /// proven at Helios' head, a block or more behind, so a read soon after
    /// one can be the balance from before it: Move reads again once
    /// `settles` has passed (2026-12-15).
    @MainActor static var movedAt: Date?
    static let settles: TimeInterval = 30
    @MainActor static var unsettled: Bool { movedAt.map { Date().timeIntervalSince($0) < settles } ?? false }

    nonisolated private static func sharedKey(_ account: String, _ net: Op.Network) -> String {
        "\(net.chainId)|\(account.lowercased())"
    }

    /// Every network's warm reading, or nil if any is missing or too old.
    /// **SHOWN AT ONCE, READ UNDERNEATH (user, 2026-12-07: "whenever i go to
    /// swap it always lags to load the public balances").** The warm-up runs
    /// once a minute and its reading opens Move for 30 s, so Swap opened
    /// from Home a minute on read every network cold, over Tor, with Public
    /// empty until each answered. A reading of any age is drawn, dated as
    /// Home dates its balance (spec 2026-12-10 item 33: after ten minutes
    /// away Move said "Reading…" over money it had read), while Move reads
    /// again; a send still reads its own balances at the tap, and
    /// `forgetShared` drops it after one.
    static let shownLife: TimeInterval = .infinity

    @MainActor static func warmHoldings(_ account: String, within life: TimeInterval = holdingsLife) -> [Int: [Held]]? {
        warmReading(account, within: life)?.held
    }

    /// Every network's warm reading under `life`, with the oldest network's
    /// stamp, or nil if any is missing or too old.
    @MainActor static func warmReading(_ account: String, within life: TimeInterval = holdingsLife) -> (at: Date, held: [Int: [Held]])? {
        var out: [Int: [Held]] = [:]
        var oldest = Date.distantFuture
        for net in Op.networks {
            guard let k = warm[sharedKey(account, net)],
                  Date().timeIntervalSince(k.at) < life else { return nil }
            out[net.chainId] = k.held
            oldest = min(oldest, k.at)
        }
        return (oldest, out)
    }

    /// One network's warm reading under `life`, or nil.
    @MainActor static func warmHeld(_ account: String, on net: Op.Network, within life: TimeInterval = shownLife) -> [Held]? {
        guard let k = warm[sharedKey(account, net)], Date().timeIntervalSince(k.at) < life else { return nil }
        return k.held
    }

    /// **THE WALLET'S OWN READING, WHERE THE NETWORK DIDN'T ANSWER (user,
    /// 2026-12-08: "even if i go to my holdings and try to swap from there
    /// it loads swap screen w/o showing it like i have no ethereum").**
    /// Holdings reads through the Wallet; Move reads the chain itself, over
    /// Tor, and an Ethereum read that no node answered left Move with
    /// nothing. What the Wallet last read for this account on `net`, for
    /// the tokens Move knows there; a send still reads its own balance.
    @MainActor static func walletHeld(_ account: String, on net: Op.Network) async -> [Held] {
        let rows = await WalletIngest.lastKnownHoldings(owner: account).filter { $0.network == Op.appName(net) }
        var known = Op.tokens(on: net)
        let last = lastRead(account, on: net)
        for t in remembered(on: net) + (appTokens[net.chainId] ?? []).map(\.token) + last.map(\.token)
        where !known.contains(where: { $0.contract?.lowercased() == t.contract?.lowercased() }) { known.append(t) }
        var out: [Held] = []
        for r in rows {
            guard let amount = r.amount, amount > 0, r.usd > 0,
                  let token = known.first(where: { t in
                      r.contract.map { t.contract?.lowercased() == $0.lowercased() }
                          ?? (t.contract == nil && t.symbol.uppercased() == r.symbol.uppercased())
                  }),
                  let units = YourAccountAcross.units(amount, decimals: token.decimals),
                  !out.contains(where: { $0.token == token }) else { continue }
            out.append(Held(token: token, units: units, price: r.usd / amount))
        }
        // What the Wallet's reading lacks stands on the last one a node gave.
        for h in last where !out.contains(where: { $0.id == h.id }) { out.append(h) }
        return out.sorted { ($0.usd ?? -1) > ($1.usd ?? -1) }
    }

    /// A send went: the warm-up's reading is from before it.
    /// The actor is cleared first: a read joined to the old task in
    /// between still began on the old generation, so it never lands in
    /// `warm`.
    static func forgetShared() async {
        await Shared.shared.forget()
        await MainActor.run { generation += 1; warm = [:]; movedAt = .now }
    }

    /// When each network's shared reading was asked for, not when it came.
    @MainActor private static var asked: [String: Date] = [:]

    /// Whether what Move opened on was asked of the chain before `opened`:
    /// taken from the warm-up, or joined while it was still on its way. Money
    /// that landed since is not in it. A warm-up the opening itself started
    /// is as good as the page's own.
    @MainActor static func askedBefore(_ opened: Date, _ account: String) -> Bool {
        Op.networks.contains { net in
            asked[sharedKey(account, net)].map { opened.timeIntervalSince($0) > 2 } ?? false
        }
    }

    /// `read`, joined to a warm-up's read under way or taken from one under
    /// `holdingsLife` old. Only Move's opening read takes it.
    /// On the main actor, where both its callers already are: the warm
    /// copy is written with no hop of its own, so the read comes back no
    /// later than it did.
    @MainActor static func readShared(_ account: String, on net: Op.Network) async -> [Held]? {
        let key = sharedKey(account, net)
        let began = generation
        let got = await Shared.shared.read(key) {
            await MainActor.run { asked[key] = .now }
            return await read(account, on: net)
        }
        if let held = got.held, generation == began { warm[key] = (got.at, held) }
        return got.held
    }
}
