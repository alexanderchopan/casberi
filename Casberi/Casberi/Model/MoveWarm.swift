import Foundation

/// **MOVE IS READ BEFORE IT OPENS (prd §1610, user: "it takes a few seconds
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
        guard let account = YourAccountKey.address, !YourAccountDemo.isDemo(account) else { return }
        if let last, Date().timeIntervalSince(last) < every { return }
        last = Date()
        for net in Op.networks {
            Task { _ = await YourAccountTokens.readShared(account, on: net) }
            Task { await YourAccountChain.readAhead(account, on: net) }
        }
        // Your Aztec account's engine too (prd §1700v): Move's Aztec line,
        // the row and the browser no longer wait out a cold start.
        AztecAccountStore.shared.warm()
        // Your Railgun wallet's sync too (prd §1728 item 3).
        RailgunHoldings.shared.warm()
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

    nonisolated private static func sharedKey(_ account: String, _ net: Op.Network) -> String {
        "\(net.chainId)|\(account.lowercased())"
    }

    /// Every network's warm reading, or nil if any is missing or too old.
    /// **SHOWN AT ONCE, READ UNDERNEATH (user, 2026-12-07: "whenever i go to
    /// swap it always lags to load the public balances").** The warm-up runs
    /// once a minute and its reading opens Move for 30 s, so Swap opened
    /// from Home a minute on read every network cold, over Tor, with Public
    /// empty until each answered. A reading up to `shownLife` old is drawn
    /// while Move reads again; a send still reads its own balances at the tap,
    /// and `forgetShared` drops it after one.
    static let shownLife: TimeInterval = 10 * 60

    @MainActor static func warmHoldings(_ account: String, within life: TimeInterval = holdingsLife) -> [Int: [Held]]? {
        var out: [Int: [Held]] = [:]
        for net in Op.networks {
            guard let k = warm[sharedKey(account, net)],
                  Date().timeIntervalSince(k.at) < life else { return nil }
            out[net.chainId] = k.held
        }
        return out
    }

    /// A send went: the warm-up's reading is from before it.
    /// The actor is cleared first: a read joined to the old task in
    /// between still began on the old generation, so it never lands in
    /// `warm`.
    static func forgetShared() async {
        await Shared.shared.forget()
        await MainActor.run { generation += 1; warm = [:] }
    }

    /// `read`, joined to a warm-up's read under way or taken from one under
    /// `holdingsLife` old. Only Move's opening read takes it.
    /// On the main actor, where both its callers already are: the warm
    /// copy is written with no hop of its own, so the read comes back no
    /// later than it did.
    @MainActor static func readShared(_ account: String, on net: Op.Network) async -> [Held]? {
        let key = sharedKey(account, net)
        let began = generation
        let got = await Shared.shared.read(key) { await read(account, on: net) }
        if let held = got.held, generation == began { warm[key] = (got.at, held) }
        return got.held
    }
}
