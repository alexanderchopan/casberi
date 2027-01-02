import Foundation
import Observation
import UIKit
import SwiftData

/// STARFISH, TACIT'S SECOND CHAIN (2026-12-16; user: "we will start with
/// reading then add more and more features").
///
/// The account your co-signer already opens at tacit.finance/starfish: ETH,
/// TAC, DAI and wstETH. It has a key of its own, made from a second message,
/// so it is asked for only when you tap something Starfish's, never as part
/// of opening Tacit.
///
/// **ONE SIGNATURE A SITTING (2026-12-17, "do all"):** the key is kept in
/// memory while you use the app, for a quarter of an hour at most, and
/// zeroed when the app goes to the background. It is never written anywhere.
///
/// **A MOVE OUTLIVES THE APP (as Tacit's take-outs, 254a10fed):** each add,
/// take-out and send is kept with its id at Starfish's leader, asked after on
/// every wallet pass with no key, and lands on its own: the balance moves,
/// a notification says so, and a deposit no block took in can be got back.
@MainActor
@Observable
final class TacitStarfish {

    static let shared = TacitStarfish()

    /// Starfish's leader: fees, room and a spend's receipt.
    static let leader = "https://api.tacit.finance/v2-beta"

    enum Phase: Equatable {
        case idle
        case connecting
        case signing
        case reading
        case failed(String)
    }

    struct Coin: Codable, Equatable, Identifiable {
        let symbol: String
        let amount: Double
        /// What it gained from Starfish's rate since it came in (Tacit's own
        /// `view`); nil when that could not be told.
        var earned: Double? = nil
        var id: String { symbol }
    }

    /// Public facts only: no root, no note.
    struct Reading: Codable, Equatable {
        let coSigner: String
        var held: [Coin]
        let asOf: Date
        /// Its whole `tacit2:` address, public: Receive's line.
        var address: String? = nil
    }

    private(set) var phase: Phase = .idle
    private var kept: Reading?
    /// Off on the demo, unless `-tacitSample starfish` drew one there.
    private(set) var shows = false
    private static let key = "tacit.starfish.v1"

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key) {
            kept = try? JSONDecoder().decode(Reading.self, from: data)
        }
        if let data = UserDefaults.standard.data(forKey: Self.movesKey),
           let list = try? JSONDecoder().decode([Move].self, from: data) {
            moves = list.filter(Self.keeps)
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { TacitStarfish.shared.dropKey() }
        }
    }

    /// A move still waiting is forgotten after two days, but never while
    /// this phone holds the only way to its money: a deposit's record
    /// (Starfish gives one back after a week) or a proven spend.
    ///
    /// An address you gave out is asked after for half a year: whoever has it
    /// may pay it late. The keys alone find it again after that.
    private static func keeps(_ m: Move) -> Bool {
        if m.kind == .paidIn { return Date.now.timeIntervalSince(m.at) < 180 * 86_400 }
        // Its terms are the only way to send one back without the keys.
        if m.kind == .swap || m.out != nil { return Date.now.timeIntervalSince(m.at) < 60 * 86_400 }
        let days: Double = !m.landed && (m.reclaim != nil || StarfishSpends.has(m.id)) ? 60 : 2
        return Date.now.timeIntervalSince(m.at) < days * 86_400
    }

    /// Refused, or in no block a week on: its deposit can come back.
    func canReclaim(_ m: Move) -> Bool {
        if m.kind == .swap { return StarfishSwap.canSendBack(m) }
        if m.out != nil { return Self.canSendOn(m) }
        return m.kind == .add && m.reclaim != nil && (m.refused || Date.now.timeIntervalSince(m.at) > 7 * 86_400)
    }

    /// The last reading, while it belongs to the Tacit account shown.
    var reading: Reading? {
        guard shows || !DemoMode.isActive, let kept, TacitAccount.shared.isMine,
              TacitAccount.shared.reading?.coSigner.lowercased() == kept.coSigner else { return nil }
        return kept
    }

    var held: [Coin] { reading?.held ?? [] }

    func held(_ symbol: String) -> Double { held.first { $0.symbol == symbol }?.amount ?? 0 }

    /// Recent enough for the totals: three days, as Tacit's own reading.
    var isCurrent: Bool {
        reading.map { Date.now.timeIntervalSince($0.asOf) < TacitAccount.countsFor } ?? false
    }

    /// One token's price in dollars, nil with none.
    static func price(_ symbol: String) -> Double? {
        let tacit = TacitAccount.shared
        return switch symbol {
        case "ETH": tacit.ethPrice
        case "TAC": tacit.tacPrice
        default: tacit.usd(coin: symbol, 1)
        }
    }

    /// One coin in dollars; nil with no price or once the reading is old.
    func usd(_ coin: Coin) -> Double? {
        guard isCurrent else { return nil }
        return Self.price(coin.symbol).map { coin.amount * $0 }
    }

    /// What the Private total adds; nil with nothing current and priced.
    var countedUSD: Double? {
        let priced = held.compactMap(usd)
        return priced.isEmpty ? nil : priced.reduce(0, +)
    }

    /// "Starfish", what it earned, and its day once the reading no longer
    /// counts.
    func fact(_ coin: Coin) -> String {
        if let reading, !isCurrent {
            return String(localized: "Starfish · read \(reading.asOf.formatted(.dateTime.month(.abbreviated).day()))")
        }
        let rate = rateWords(coin.symbol)
        if let e = coin.earned, e > 0, e * (Self.price(coin.symbol) ?? 0) >= 0.005 || e >= 0.0001 {
            let earned = String(localized: "earned \(Self.amountText(e, coin.symbol))")
            return ["Starfish", rate, earned].compactMap { $0 }.joined(separator: " · ")
        }
        return ["Starfish", rate].compactMap { $0 }.joined(separator: " · ")
    }

    /// The row at the end of Tacit's list: what a tap does, or where the
    /// read is, and whether it stopped short.
    var row: (name: String, fact: String?, warns: Bool) {
        switch phase {
        case .connecting: return ("Starfish", String(localized: "Connecting privately…"), false)
        case .signing: return ("Starfish", String(localized: "Waiting for your co-signer"), false)
        case .reading: return ("Starfish", String(localized: "Reading…"), false)
        case .failed(let why): return (why, String(localized: "Read again"), true)
        case .idle: break
        }
        guard let reading else { return (String(localized: "Read Starfish"), String(localized: "Your co-signer signs once"), false) }
        return ("Starfish", [reading.held.isEmpty ? String(localized: "Nothing there") : nil, String(localized: "Read again")]
            .compactMap { $0 }.joined(separator: " · "), false)
    }

    /// The read row stands: never read, old, stopped or under way. A move
    /// lands on its own now, so it no longer asks for a read.
    var needsReading: Bool {
        if case .failed = phase { return true }
        return reading == nil || !isCurrent || isBusy
    }

    var isBusy: Bool {
        switch phase {
        case .connecting, .signing, .reading: true
        case .idle, .failed: false
        }
    }

    // MARK: - The key, once a sitting

    /// The root, in memory only: zeroed by `dropKey`, never written.
    @ObservationIgnored private var root: [UInt8] = []
    @ObservationIgnored private var rootAt: Date?
    static let keyFor: TimeInterval = 15 * 60

    /// The key, asking your co-signer only when none is held. `signing`
    /// runs just before the ask, so a page says what it waits on.
    func key(_ coSigner: String, signing: () -> Void) async throws -> [UInt8] {
        #if DEBUG && targetEnvironment(simulator)
        if MoneyRehearsal.isOn { return MoneyRehearsal.root }
        #endif
        if !root.isEmpty, let rootAt, Date.now.timeIntervalSince(rootAt) < Self.keyFor {
            self.rootAt = .now
            return root
        }
        dropKey()
        // Tor first, so a signature is never spent on a read that cannot
        // leave (`TacitAccount.open`).
        guard await Self.torReady() else { throw TacitEngineWire.Failure(name: "Tor", message: "Tor could not connect") }
        signing()
        root = try await TacitPocket.signInStarfish(coSigner: coSigner)
        rootAt = .now
        return root
    }

    /// The key goes: the app went to the background, or `forget`.
    func dropKey() {
        for i in root.indices { root[i] = 0 }
        root = []
        rootAt = nil
    }

    var holdsKey: Bool { !root.isEmpty }

    // MARK: - Reading

    /// Asks `coSigner` to open the account (unless this sitting already
    /// did), reads it once and keeps what it holds. A cancelled ask leaves
    /// the page as it was.
    func read(coSigner: String) async {
        guard !DemoMode.isActive, !isBusy, !TacitAccount.shared.isBusy else { return }
        guard !StarfishSwap.shared.busy else { phase = .failed(StarfishSwap.waitWords); return }
        phase = .connecting
        do {
            let root = try await key(coSigner) { phase = .signing }
            phase = .reading
            let read = try await TacitEngine.shared.starfishRead(root: root)
            let me = coSigner.lowercased()
            let held = read.held.compactMap { coin -> Coin? in
                guard let amount = TacitEngineWire.tac(coin.units) else { return nil }
                let earned = coin.earned.flatMap(TacitEngineWire.tac).map { NSDecimalNumber(decimal: $0).doubleValue }
                return Coin(symbol: coin.symbol, amount: NSDecimalNumber(decimal: amount).doubleValue, earned: earned)
            }
            // A coin that could not be read is an outage, never a zero.
            guard held.count == read.held.count, !held.isEmpty else {
                throw TacitEngineWire.Failure(name: "BadReply", message: "an amount could not be read")
            }
            let address = try? await TacitEngine.shared.starfishAddress(root: root)
            keep(Reading(coSigner: me, held: held.filter { $0.amount > 0 }, asOf: .now, address: address?.address ?? kept?.address))
            // What the read shows: a move it already counts goes, so its
            // landing is never added twice.
            for m in moves where m.kind != .tacIn && m.kind != .paidIn && !m.refused {
                if m.kind == .swap {
                    // What the read shows is less it already.
                    if m.swap?.left != true, await StarfishSwap.shared.hasLeft(m) { update(m.id) { $0.swap?.left = true } }
                    continue
                }
                if m.id.hasPrefix(Self.foundPrefix) { continue }
                if m.id.hasPrefix("local:") {
                    // One the leader never took stands until you send it
                    // through Ethereum, and then until it is due.
                    let since = m.silent == true ? m.forcedAt.map { $0.addingTimeInterval(90 * 60) } : m.at.addingTimeInterval(4 * 60)
                    if let since, since < .now { moves.removeAll { $0.id == m.id } }
                } else if let s = try? await TacitEngine.shared.starfishStatus(id: m.id), s.ok, s.status == "landed" {
                    if let n = m.gift { updateGift(n) { $0.seen = true } }
                    moves.removeAll { $0.id == m.id }
                }
            }
            keepMoves()
            await readGifts(root: root, coSigner: me)
            NSLog("tacitEngine| starfish | read in %d ms", read.ms)
            phase = .idle
            await TacitAccount.shared.readPriceIfStale()
            await findHeld(root: root)
            // The Tide Pool is these same keys': read with them, in turn.
            await TacitTide.shared.read(root: root, coSigner: me)
            await StarfishSwap.shared.find(root: root, coSigner: me)
        } catch is CancellationError {
            phase = .idle
        } catch {
            if let f = error as? TacitEngineWire.Failure { privateLog("tacitEngine| starfish | FAILED %@: %@", f.name, f.message) }
            let words = Self.depositWords(error)
            phase = .failed(words == String(localized: "Tacit could not be read") ? String(localized: "Starfish could not be read") : words)
        }
        stopEngineIfIdle()
    }

    /// A deposit found on Ethereum, not made on this phone.
    private static let foundPrefix = "found:"

    /// **A DEPOSIT OUTLIVES THE PHONE THAT MADE IT.** What brings one back is
    /// kept here, so a new phone had no way to a deposit no block took.
    /// Starfish's contract lists every deposit it holds: yours stands as the
    /// row it would have had. Nothing is said when the list can't be read,
    /// and the balance above never waits on it.
    private func findHeld(root: [UInt8]) async {
        guard let owner = YourAccountKey.address,
              let found = try? await TacitEngine.shared.starfishHeldDeposits(root: root, owner: owner) else { return }
        moves.removeAll { m in m.id.hasPrefix(Self.foundPrefix) && !found.contains { Self.sameDeposit($0.reclaim, m.reclaim) } }
        for d in found {
            guard !moves.contains(where: { Self.sameDeposit(d.reclaim, $0.reclaim) }), let symbol = Self.symbol(d.asset), let units = Double(d.reclaim.amount), units > 0 else { continue }
            moves.insert(Move(id: Self.foundPrefix + d.reclaim.body.lowercased(), kind: .add, symbol: symbol, amount: units / 1e8,
                              at: Date(timeIntervalSince1970: d.madeAt), reclaim: d.reclaim), at: 0)
        }
        keepMoves()
    }

    private static func sameDeposit(_ a: TacitEngineWire.StarfishReclaim, _ b: TacitEngineWire.StarfishReclaim?) -> Bool {
        guard let b else { return false }
        // Tacit's record may leave out the 0x that Ethereum's list has.
        return a.body.lowercased().suffix(64) == b.body.lowercased().suffix(64)
            && a.refund.lowercased().suffix(40) == b.refund.lowercased().suffix(40) && a.amount == b.amount
    }

    /// With Tacit itself closed and nothing under way, the page goes. The
    /// key stays here, in memory, for the sitting.
    func stopEngineIfIdle() {
        // A quote on show waits in that page for the hold.
        for waiting in [deposit, takeOut, combining] { if case .quoted = waiting { return } }
        if !TacitAccount.shared.isOpen, !TacitAccount.shared.isBusy, !TacitTide.shared.needsEngine, !StarfishReceive.shared.isBusy, !combineBusy, !depositBusy, !takeOutBusy, !moveBusy, !forceBusy, !giftBusy, !StarfishSwap.shared.needsEngine {
            TacitEngine.shared.stop()
        }
    }

    /// Tor connected, or no Tor on this phone: a minute and a half at most.
    static func torReady() async -> Bool {
        guard TorRoute.available, !TorClient.shared.isConnected else { return true }
        let began = Date()
        TorClient.shared.start()
        while !TorClient.shared.isConnected, Date().timeIntervalSince(began) < 90 {
            try? await Task.sleep(for: .milliseconds(500))
        }
        return TorClient.shared.isConnected
    }

    // MARK: - What Starfish takes now, with no key

    struct Terms: Equatable {
        /// Room under each token's cap, and its deposit fee, in the token.
        let room: [String: Double]
        let fee: [String: Double]
        let seconds: Int
        let at: Date
        /// What leaving takes, on top of the amount.
        var spend: [String: Double] = [:]
        /// A share's worth in its token: its rise is Starfish's rate.
        var price: [String: Double] = [:]
    }

    private(set) var terms: Terms?

    /// Read when a page opens, a minute apart at most: a full pool or a
    /// fee is said before your co-signer is asked anything.
    func readTerms() async {
        if DemoMode.isActive {
            #if DEBUG
            if shows, terms == nil {
                // `-starfishFull ETH`: that token's pool full on the demo, for "Tell me when there's room".
                let full = UserDefaults.standard.string(forKey: "starfishFull")
                terms = Terms(room: ["ETH": 5, "TAC": 300_000, "DAI": 20_000, "wstETH": 5].mapValues { $0 }.merging(full.map { [$0: 0] } ?? [:]) { _, b in b },
                              fee: ["ETH": 0.0002, "TAC": 4, "DAI": 6, "wstETH": 0.0002], seconds: 300, at: .now,
                              spend: ["ETH": 0.00016, "TAC": 0.4, "DAI": 0.6, "wstETH": 0.00013])
            }
            #endif
            return
        }
        if let t = terms, Date.now.timeIntervalSince(t.at) < 60 { return }
        guard let t = try? await TacitEngine.shared.starfishTerms() else { return }
        var room: [String: Double] = [:], fee: [String: Double] = [:], price: [String: Double] = [:], spend: [String: Double] = [:]
        for a in t.assets {
            guard let symbol = Self.symbol(a.asset) else { continue }
            room[symbol] = TacitEngineWire.tac(a.room).map { NSDecimalNumber(decimal: $0).doubleValue }
            fee[symbol] = TacitEngineWire.tac(a.fee).map { NSDecimalNumber(decimal: $0).doubleValue }
            spend[symbol] = TacitEngineWire.tac(a.spendFee).map { NSDecimalNumber(decimal: $0).doubleValue }
            price[symbol] = a.price.flatMap(TacitEngineWire.eth).map { NSDecimalNumber(decimal: $0).doubleValue }
        }
        terms = Terms(room: room, fee: fee, seconds: t.seconds, at: .now, spend: spend, price: price)
        mark(price)
        await tellRoom()
        stopEngineIfIdle()
    }

    // MARK: - Its rate, measured (2026-12-17)

    /// **STARFISH PUBLISHES NO RATE, SO IT IS MEASURED:** a share's worth,
    /// kept about twice a day for two months, and the rise between the
    /// oldest and newest mark, a year's worth. None under a day of marks,
    /// as Tacit's own.
    struct PriceMark: Codable, Equatable { let at: Date; let price: Double }
    private static let marksKey = "tacit.starfish.prices.v1"
    @ObservationIgnored private lazy var marks: [String: [PriceMark]] =
        UserDefaults.standard.data(forKey: Self.marksKey).flatMap { try? JSONDecoder().decode([String: [PriceMark]].self, from: $0) } ?? [:]

    private func mark(_ price: [String: Double]) {
        var changed = false
        for (symbol, p) in price where p > 0 {
            var list = marks[symbol] ?? []
            if let last = list.last, Date.now.timeIntervalSince(last.at) < 6 * 3600 { continue }
            list.append(PriceMark(at: .now, price: p))
            list.removeAll { Date.now.timeIntervalSince($0.at) > 60 * 86_400 }
            marks[symbol] = list
            changed = true
        }
        if changed, let data = try? JSONEncoder().encode(marks) { DefaultsWrite.set(data, forKey: Self.marksKey) }
    }

    /// A year's rise at the pace measured, or nil under a day of marks.
    func rate(_ symbol: String) -> Double? {
        #if DEBUG
        if DemoMode.isActive, shows { return ["ETH": 0.021, "TAC": 0.064, "DAI": 0.038, "wstETH": 0.012][symbol] }
        #endif
        guard let list = marks[symbol], let a = list.first, let b = list.last,
              b.at.timeIntervalSince(a.at) >= 86_400, a.price > 0 else { return nil }
        return Self.yearly(from: a.price, to: b.price, days: b.at.timeIntervalSince(a.at) / 86_400)
    }

    nonisolated static func yearly(from a: Double, to b: Double, days: Double) -> Double? {
        guard a > 0, b > 0, days > 0 else { return nil }
        return max(0, pow(b / a, 365 / days) - 1)
    }

    /// "2.1%", as Earn writes a rate; nil with none measured.
    func rateWords(_ symbol: String) -> String? {
        AaveLend.rateOnly(rate(symbol))
    }

    // MARK: - Told when there is room (2026-12-17)

    /// **A FULL POOL TELLS YOU WHEN IT OPENS:** the tokens you asked about,
    /// read with Starfish's terms on every wallet pass (no key), and one
    /// notification when one has room again.
    private static let roomKey = "tacit.starfish.roomWanted.v1"
    private(set) var roomWanted: Set<String> = Set(UserDefaults.standard.data(forKey: TacitStarfish.roomKey).flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? [])

    func wantRoom(_ symbol: String) {
        roomWanted.insert(symbol)
        DefaultsWrite.set((try? JSONEncoder().encode(Array(roomWanted))) ?? Data(), forKey: Self.roomKey)
    }

    /// Full: under twice the deposit fee of room, or none.
    func isFull(_ symbol: String) -> Bool {
        guard let room = terms?.room[symbol] else { return false }
        return room <= max(0.000_01, (terms?.fee[symbol] ?? 0) * 2)
    }

    private func tellRoom() async {
        guard !roomWanted.isEmpty, terms != nil else { return }
        for symbol in roomWanted.sorted() where !isFull(symbol) {
            roomWanted.remove(symbol)
            DefaultsWrite.set((try? JSONEncoder().encode(Array(roomWanted))) ?? Data(), forKey: Self.roomKey)
            await Notifications.outcome(.readyToUse, id: "starfish:room:\(symbol):\(Int(Date().timeIntervalSince1970))", place: "Starfish",
                                        body: String(localized: "Starfish has room for \(symbol) again"), mark: TacitAccount.name)
        }
    }

    /// "In about 5 minutes": Starfish's own block time.
    var arrives: String {
        let minutes = max(1, Int(((Double(terms?.seconds ?? 300)) / 60).rounded()))
        return String(localized: "In about \(minutes) minutes")
    }

    /// A stop before Review: the pool is full, or nearly.
    func roomStop(_ symbol: String, amount: Double) -> String? {
        guard let room = terms?.room[symbol], amount > room else { return nil }
        return room < 0.000_01 ? String(localized: "Starfish is full for \(symbol) right now")
            : String(localized: "Starfish has room for \(Self.amountText(room, symbol)) right now")
    }

    // MARK: - Moves under way

    struct Move: Codable, Equatable, Identifiable {
        enum Kind: String, Codable {
            case add, takeOut, send
            /// TAC from Tacit's first chain into one of these keys' boxes,
            /// to be finished into Starfish (`finishMove`).
            case tacIn
            /// Your address for one token, any wallet can pay it, to be
            /// finished into Starfish (`StarfishReceive`).
            case paidIn
            /// Two pieces of a token made one: only its fee leaves.
            case combine
            /// One token for another, both private (`StarfishSwap`).
            case swap
        }
        /// The spend's id at Starfish's leader; `box:<n>` for a TAC box.
        var id: String
        let kind: Kind
        let symbol: String
        /// What lands (add) or leaves with its fee (take-out, send).
        let amount: Double
        let at: Date
        /// Starfish's fee inside `amount`, for a take-out or a send.
        var fee: Double? = nil
        /// What arrives: the balance falls by `amount`, but nobody is told
        /// the fee reached them.
        var moved: Double { max(0, amount - (fee ?? 0)) }
        /// An add: what a reclaim needs if no block takes it in.
        var reclaim: TacitEngineWire.StarfishReclaim? = nil
        var refused = false
        var landed = false
        /// A TAC box: its address and index; what it holds once it does.
        var box: String? = nil
        var n: Int? = nil
        var ready: Double? = nil
        /// Whom a private send paid, shortened.
        var to: String? = nil
        /// The leader never answered: proved here, taken by nobody.
        var silent: Bool? = nil
        /// Queued on Ethereum by your account (`force`).
        var forcedAt: Date? = nil
        /// You were told it is stuck.
        var toldStuck: Bool? = nil
        /// A send that paid a claim link: the link's number (`Gift`).
        var gift: Int? = nil
        /// `paidIn`: handed to the relay then, so what it holds is on its way.
        var finishedAt: Date? = nil
        /// `paidIn`: tied to your co-signer for Tacit's rewards.
        var rewards: Bool? = nil
        /// `paidIn`: whose Starfish it leads to.
        var coSigner: String? = nil
        /// `add`: the `paidIn` row it was finished from.
        var from: String? = nil
        /// `swap`: what it buys and how to follow it.
        var swap: StarfishSwap.Leg? = nil
        /// A take-out that arrives as another token.
        var out: OutLeg? = nil
    }

    /// **A TAKE-OUT AS ANOTHER TOKEN.** What leaves Starfish goes to a
    /// one-time address only its terms can open; Tacit's relay trades it
    /// there and the trade pays the address you named, or does not happen.
    /// A price under its least for two hours and the token that left goes
    /// to that address instead. Its terms are kept before anything leaves:
    /// they are how your account sends it on if the relay is gone.
    struct OutLeg: Codable, Equatable {
        /// The token it arrives as, and the least of it.
        let symbol: String
        let least: Double
        /// What it sells, with no fee: `amount` on the row has Starfish's.
        let sold: Double
        let deadline: Date
        /// The engine's own terms, handed back to it as they came.
        let record: String
        /// Out of Starfish, and out of the balance shown.
        var left = false
        /// Seen at its one-time address.
        var funded = false
        /// Its time ran out with the money still at its one-time address.
        var lateAt: Date? = nil
        /// Your account sent it on then.
        var askedAt: Date? = nil
    }

    /// A token a take-out can arrive as. Tacit's relay trades into any
    /// token; these are the ones Casberi has a mark and the decimals for.
    struct OutToken: Equatable, Hashable {
        let symbol: String
        let contract: String
        let decimals: Int
    }

    nonisolated static let outTokens: [OutToken] = [
        OutToken(symbol: "USDC", contract: "0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48", decimals: 6),
        OutToken(symbol: "USDT", contract: "0xdac17f958d2ee523a2206206994597c13d831ec7", decimals: 6),
        OutToken(symbol: "DAI", contract: "0x6b175474e89094c44da98b954eedeac495271d0f", decimals: 18),
        OutToken(symbol: "wstETH", contract: "0x7f39c581f595b53c5cb19bd0b3f8da6c935e2ca0", decimals: 18),
        OutToken(symbol: "WBTC", contract: "0x2260fac5e5542a773aa44fbcfedf7c193bc2c599", decimals: 8),
        OutToken(symbol: "LINK", contract: "0x514910771af9ca656af840dff83e8264ecf986ca", decimals: 18),
        OutToken(symbol: "UNI", contract: "0x1f9840a85d5af5bf1d1762f925bdaddc4201f984", decimals: 18),
        OutToken(symbol: "AAVE", contract: "0x7fc66500c84a76ad7e9c93437bfc5ac33e2ddae9", decimals: 18),
        OutToken(symbol: "TAC", contract: "0xa1313eb9f3a445606d9583bcac3ebeb56a858279", decimals: 18),
    ]

    /// What `symbol` can be taken out as. Tacit trades all four of Starfish's
    /// tokens on the way out, TAC through its own TAC pool.
    nonisolated static func takesOutAs(_ symbol: String) -> [OutToken] {
        ["ETH", "TAC", "DAI", "wstETH"].contains(symbol) ? outTokens.filter { $0.symbol != symbol } : []
    }

    /// The relay sends one on by itself once its time is up; half an hour
    /// past that, your account can.
    static func canSendOn(_ m: Move) -> Bool {
        guard let o = m.out, o.lateAt != nil, Date.now > o.deadline.addingTimeInterval(30 * 60) else { return false }
        return o.askedAt.map { Date.now.timeIntervalSince($0) > 15 * 60 } ?? true
    }

    private(set) var moves: [Move] = []
    private static let movesKey = "tacit.starfish.moves.v1"
    @ObservationIgnored private var watching: Set<String> = []
    /// Sends the engine still waits on: it hands one Starfish let go of over
    /// again, so a refusal read here meanwhile is not the end of it.
    @ObservationIgnored private var following: Set<String> = []

    private func keepMoves() {
        StarfishSpends.keepOnly(moves.map(\.id))
        if let data = try? JSONEncoder().encode(moves) { DefaultsWrite.set(data, forKey: Self.movesKey) }
    }

    func add(_ move: Move) {
        moves.removeAll { $0.id == move.id }
        moves.append(move)
        keepMoves()
        // A TAC box is asked after only once Tacit's take-out to it is
        // under way; one opened and left is not read for two days.
        if move.kind != .tacIn || shown(move) { Task { watch(move) } }
    }

    /// Every wallet pass (`WalletIngest`, beside Tacit's own): each move
    /// not yet landed is asked after, with no key.
    func resume() {
        guard !DemoMode.isActive else { return }
        // Keyless: the room you asked about, and a mark for the rate.
        if !roomWanted.isEmpty || kept != nil { Task { await readTerms() } }
        if !StarfishPosts.posts.isEmpty { Task { await askAfterPosts(); stopEngineIfIdle() } }
        for m in moves where !m.landed && !m.refused && (m.kind != .tacIn || shown(m)) { watch(m) }
    }

    /// The words under a move's row.
    func line(_ m: Move) -> String {
        let slow = Date.now.timeIntervalSince(m.at) > max(600, Double(terms?.seconds ?? 300) * 2)
        switch m.kind {
        case .add where canReclaim(m): return String(localized: "Not taken · Get it back")
        case .swap: return StarfishSwap.line(m, slow: slow)
        case _ where m.out != nil && Self.canSendOn(m): return String(localized: "Not swapped · Send it as \(m.symbol)")
        case _ where m.out?.lateAt != nil: return String(localized: "Not swapped · Going as \(m.symbol)")
        case _ where m.out?.left == true: return String(localized: "Swapping to \(m.out?.symbol ?? "")")
        case .tacIn where m.ready != nil: return String(localized: "Ready · Finish moving")
        case .tacIn: return String(localized: "Leaving Tacit for Starfish")
        case .paidIn: return String(localized: "Arrived · Finish adding")
        case _ where m.forcedAt != nil: return String(localized: "Sent through Ethereum")
        case _ where canForce(m): return String(localized: "Stuck · Send through Ethereum")
        case _ where m.silent == true: return String(localized: "Waiting to hear from Starfish")
        case _ where slow: return String(localized: "Waiting on Starfish's next block")
        case .add: return String(localized: "On its way to Starfish")
        case .takeOut: return m.to.map { String(localized: "On its way to \($0)") } ?? String(localized: "On its way back")
        case .send: return m.to.map { String(localized: "Being sent privately to \($0)") } ?? String(localized: "Being sent privately")
        case .combine: return String(localized: "Combining")
        }
    }

    /// A TAC box shows once the take-out to it is under way or done.
    func shown(_ m: Move) -> Bool {
        // A link's own row says it, unless it is stuck.
        if m.gift != nil { return canForce(m) || m.forcedAt != nil }
        // Another co-signer's address waits until it is yours again.
        if m.kind == .paidIn { return m.ready != nil && !StarfishReceive.onItsWay(m) && m.coSigner == YourAccountFacts.coSigners.first?.lowercased() }
        guard m.kind == .tacIn else { return true }
        if m.ready != nil { return true }
        return TacitOut.shared.leaving.contains { $0.to.lowercased() == m.box?.lowercased() }
    }

    private func watch(_ m: Move) {
        guard !following.contains(m.id), watching.insert(m.id).inserted else { return }
        Task {
            defer { watching.remove(m.id) }
            let began = Date()
            while Date().timeIntervalSince(began) < 30 * 60 {
                guard let now = moves.first(where: { $0.id == m.id }), !now.landed, !now.refused else { return }
                await tellStuck(now)
                if now.silent == true, now.forcedAt == nil {
                    await askAfterPosts()
                    guard moves.contains(where: { $0.id == m.id }) else { stopEngineIfIdle(); return }
                }
                if now.kind == .tacIn {
                    if let box = now.box, let b = try? await TacitEngine.shared.starfishBox(address: box), b.ready,
                       let tac = TacitEngineWire.eth(b.held) {
                        update(m.id) { $0.ready = NSDecimalNumber(decimal: tac).doubleValue }
                        await Notifications.outcome(.needsYou, id: "starfish:box:" + m.id, place: "Starfish",
                                                    body: String(localized: "Your TAC is ready to finish moving into Starfish"), mark: TacitAccount.name)
                        return
                    }
                } else if now.kind == .swap {
                    if await StarfishSwap.shared.look(now) { stopEngineIfIdle(); return }
                } else if now.out != nil {
                    if await lookOut(now) { stopEngineIfIdle(); return }
                } else if now.kind == .paidIn {
                    if await StarfishReceive.shared.look(now) { return }
                    // Given out a while ago: once a wallet pass is enough.
                    if Date.now.timeIntervalSince(now.at) > 30 * 60 { stopEngineIfIdle(); return }
                } else if now.id.hasPrefix(Self.foundPrefix) {
                    // Starfish's leader has no name for it: the contract says.
                    if let r = now.reclaim, await depositHeld(r) == false { drop(now.id) }
                    stopEngineIfIdle()
                    return
                } else if !now.id.hasPrefix("local:"), let s = try? await TacitEngine.shared.starfishStatus(id: now.id) {
                    if s.ok, s.status == "landed" { await landed(now); return }
                    // Let go for one that paid more is not refused: the row
                    // and its proof stand. A deposit's money is on Ethereum
                    // meanwhile, so past `stuckAfter` that is looked at.
                    let mayReturn = s.evicted && (now.kind != .add || Date.now.timeIntervalSince(now.at) < Self.stuckAfter)
                    if s.status == "refused", !mayReturn { await refused(now); return }
                }
                stopEngineIfIdle()
                try? await Task.sleep(for: followWait(15))
            }
        }
    }

    func drop(_ id: String) {
        moves.removeAll { $0.id == id }
        keepMoves()
    }

    func update(_ id: String, _ change: (inout Move) -> Void) {
        guard let i = moves.firstIndex(where: { $0.id == id }) else { return }
        change(&moves[i])
        keepMoves()
    }

    /// The balance moves by what landed, no read needed.
    private func count(_ m: Move, sign: Double) {
        guard var r = kept else { return }
        var held = r.held
        if let i = held.firstIndex(where: { $0.symbol == m.symbol }) {
            let now = max(0, held[i].amount + sign * m.amount)
            held[i] = Coin(symbol: m.symbol, amount: now, earned: held[i].earned)
        } else if sign > 0 {
            held.append(Coin(symbol: m.symbol, amount: m.amount))
        }
        r.held = held.filter { $0.amount > 0 }
        keep(r)
    }

    /// What a swap sells is out of Starfish: counted out once.
    func swapLeft(_ id: String) {
        guard let m = moves.first(where: { $0.id == id }), m.swap?.left == false else { return }
        update(id) { $0.swap?.left = true }
        count(m, sign: -1)
    }

    /// Landed: the balance moves by it, and you are told.
    private func landed(_ m: Move) async {
        update(m.id) { $0.landed = true }
        count(m, sign: m.kind == .add ? 1 : -1)
        moves.removeAll { $0.id == m.id }
        // A swap's address is used once: finished, nobody else will pay it.
        moves.removeAll { $0.id == m.from && StarfishSwap.isBox($0.n) }
        keepMoves()
        // Starfish's leader says it holds its money now.
        if let n = m.gift { updateGift(n) { $0.seen = true } }
        let amount = Self.amountText(gifts.first { $0.n == m.gift }?.amount ?? m.moved, m.symbol)
        let body = switch m.kind {
        case .send where m.gift != nil: String(localized: "Your \(amount) link can be claimed")
        case .add: String(localized: "\(amount) is in Starfish")
        case .takeOut: m.to.map { String(localized: "\(amount) left Starfish for \($0)") } ?? String(localized: "\(amount) left Starfish for your account")
        case .combine: String(localized: "Your \(m.symbol) in Starfish is combined")
        default: String(localized: "\(amount) sent privately")
        }
        let rowTitle = switch m.kind {
        case .add: String(localized: "Added \(amount) to Starfish")
        case .takeOut: m.to.map { String(localized: "Sent \(amount) from Starfish to \($0)") } ?? String(localized: "Took \(amount) out of Starfish")
        case .combine: String(localized: "Combined your \(m.symbol) in Starfish")
        default: String(localized: "Sent \(amount) privately on Starfish")
        }
        landRow(id: m.id, title: rowTitle)
        // Only a send went out; the rest are your own money, now in place.
        await Notifications.outcome(m.kind == .send || m.to != nil ? .moveSent : m.kind == .combine ? .readyToUse : .moveArrived,
                                    id: "starfish:" + m.id, place: "Starfish", body: body, mark: TacitAccount.name)
    }

    /// **IN TRANSACTIONS (2026-12-17):** a move that landed stays, as
    /// Tacit's own do: a Wallet row under the private-activity prefix,
    /// once per move, kept to retry if the save fails (`PrivateActivity`).
    func landRow(id: String, title: String) {
        guard !DemoMode.isActive, let context = SharedStore.live?.mainContext else { return }
        let ref = PrivateMoney.activityPrefix + "starfish-" + id
        guard ((try? context.fetchCount(FetchDescriptor<Thing>(predicate: #Predicate { $0.sourceRef == ref }))) ?? 0) == 0 else { return }
        let thing = Thing(kind: .link, title: title, content: "", source: "Wallet", capturedAt: .now, sourceRef: ref)
        context.insert(thing)
        PrivateActivity.keep(PrivateActivity.Unsaved.Row(ref: ref, title: title, content: "", at: thing.capturedAt), in: context)
    }

    /// Refused: a take-out or send never left; an add waits to be got back.
    private func refused(_ m: Move) async {
        if let n = m.gift { gifts.removeAll { $0.n == n } }
        let amount = Self.amountText(m.moved, m.symbol)
        if m.kind == .combine {
            // Only its fee is in the record: no figure is "where it was".
            moves.removeAll { $0.id == m.id }
            keepMoves()
            await Notifications.outcome(.moveFailed, id: "starfish:refused:" + m.id, place: "Starfish",
                                        body: String(localized: "Starfish didn't combine your \(m.symbol). It stayed as it was"), mark: TacitAccount.name)
        } else if m.kind == .add, let r = m.reclaim, await depositHeld(r) == false {
            // Tacit's relay sends a deposit no block took back to the
            // account that paid: nothing is left to get back.
            moves.removeAll { $0.id == m.id }
            keepMoves()
            await Notifications.outcome(.moveReturned, id: "starfish:refused:" + m.id, place: "Starfish",
                                        body: String(localized: "Starfish didn't take your \(amount). It was sent back to your account"), mark: TacitAccount.name)
        } else if m.kind == .add, m.reclaim != nil {
            update(m.id) { $0.refused = true }
            await Notifications.outcome(.needsYou, id: "starfish:refused:" + m.id, place: "Starfish",
                                        body: String(localized: "Starfish didn't take your \(amount). Open Casberi to get it back"), mark: TacitAccount.name)
        } else {
            moves.removeAll { $0.id == m.id }
            keepMoves()
            await Notifications.outcome(.moveFailed, id: "starfish:refused:" + m.id, place: "Starfish",
                                        body: String(localized: "Starfish didn't take it. Your \(amount) stayed where it was"), mark: TacitAccount.name)
        }
    }

    /// Whether Ethereum still holds a deposit no block took in; nil when it
    /// could not be read, which is never taken as "gone". The landing
    /// contract's own record, keyed by the same words its `reclaim` takes.
    private func depositHeld(_ r: TacitEngineWire.StarfishReclaim) async -> Bool? {
        guard let call = try? await TacitEngine.shared.starfishReclaimCall(r), call.to.lowercased() == Self.landing,
              call.data.count > 10, let args = SafeABI.hexBytes(String(call.data.dropFirst(10))),
              let keySel = SafeABI.hexBytes("0aea3f4f"), let heldSel = SafeABI.hexBytes("1808eeb8"),
              let key = try? await YourAccountChain.ethCall(YourAccountOp.ethereum, to: call.to, data: keySel + args),
              let keyBytes = SafeABI.hexBytes(key), keyBytes.count == 32,
              let record = try? await YourAccountChain.ethCall(YourAccountOp.ethereum, to: call.to, data: heldSel + keyBytes),
              let words = SafeABI.hexBytes(record), words.count >= 96 else { return nil }
        return words[12..<32].contains { $0 != 0 }
    }

    /// Get back a deposit no block took in: the landing contract's
    /// `reclaim`, sent by your account after Face ID. Run against Ethereum
    /// first, so one asked too soon goes nowhere.
    private(set) var reclaiming: String?
    private(set) var reclaimWords: String?

    func reclaim(_ m: Move) async {
        if m.kind == .swap { await swapBack(m); return }
        if m.out != nil { await outSendOn(m); return }
        guard let r = m.reclaim, reclaiming == nil else { return }
        reclaiming = m.id
        reclaimWords = nil
        defer { reclaiming = nil }
        if await depositHeld(r) == false {
            moves.removeAll { $0.id == m.id }
            keepMoves()
            reclaimWords = String(localized: "Starfish already sent it back to your account")
            stopEngineIfIdle()
            return
        }
        do {
            let call = try await TacitEngine.shared.starfishReclaimCall(r)
            guard call.to.lowercased() == Self.landing else { throw TacitEngineWire.Failure(name: "Unchecked", message: "not Starfish's contract") }
            let result = try await YourAccountChain.privateCalls([(to: call.to, data: call.data, value: "0")], on: YourAccountOp.ethereum,
                                                               reason: String(localized: "Get back from Starfish"), stage: { _ in })
            if case .dryRun = result.outcome { throw TacitEngineWire.Failure(name: "Unchecked", message: "nothing was sent") }
            moves.removeAll { $0.id == m.id }
            keepMoves()
        } catch is CancellationError {
        } catch {
            // The week only while it has not passed; otherwise what went wrong.
            reclaimWords = Date.now.timeIntervalSince(m.at) < 7 * 86_400
                ? String(localized: "Starfish returns deposits after a week")
                : Self.depositWords(error)
            privateLog("tacitEngine| starfish | reclaim: %@", String(describing: error))
        }
        stopEngineIfIdle()
    }

    /// A swap the relay never ran nor sent back: your account asks Tacit's
    /// router to, once its time has run out. It pays only the swap's own
    /// address, where it is finished back into Starfish.
    private func swapBack(_ m: Move) async {
        guard reclaiming == nil, let record = m.swap?.record else { return }
        reclaiming = m.id
        reclaimWords = nil
        defer { reclaiming = nil }
        do {
            let call = try await TacitEngine.shared.starfishSwapBack(record: record)
            guard call.to.lowercased() == StarfishSwap.router else { throw TacitEngineWire.Failure(name: "Unchecked", message: "not Tacit's router") }
            let result = try await YourAccountChain.privateCalls([(to: call.to, data: call.data, value: "0")], on: YourAccountOp.ethereum,
                                                               reason: String(localized: "Get back from Starfish"), stage: { _ in })
            if case .dryRun = result.outcome { throw TacitEngineWire.Failure(name: "Unchecked", message: "nothing was sent") }
            update(m.id) { $0.swap?.askedAt = .now }
            watch(m)
        } catch is CancellationError {
        } catch {
            reclaimWords = Self.depositWords(error)
            privateLog("tacitEngine| starfish | swap back: %@", String(describing: error))
        }
        stopEngineIfIdle()
    }

    /// A take-out as another token the relay never traded nor sent on: your
    /// account asks Tacit's router to, once its time has run out. It pays
    /// only the address the take-out named, in the token that left.
    private func outSendOn(_ m: Move) async {
        guard reclaiming == nil, let record = m.out?.record else { return }
        reclaiming = m.id
        reclaimWords = nil
        defer { reclaiming = nil }
        do {
            let call = try await TacitEngine.shared.starfishOutBack(record: record)
            guard call.to.lowercased() == StarfishSwap.router else { throw TacitEngineWire.Failure(name: "Unchecked", message: "not Tacit's router") }
            let result = try await YourAccountChain.privateCalls([(to: call.to, data: call.data, value: "0")], on: YourAccountOp.ethereum,
                                                               reason: String(localized: "Send on from Starfish"), stage: { _ in })
            if case .dryRun = result.outcome { throw TacitEngineWire.Failure(name: "Unchecked", message: "nothing was sent") }
            update(m.id) { $0.out?.askedAt = .now }
            watch(m)
        } catch is CancellationError {
        } catch {
            reclaimWords = Self.depositWords(error)
            privateLog("tacitEngine| starfish | out send on: %@", String(describing: error))
        }
        stopEngineIfIdle()
    }

    /// What a take-out as another token sells is out of Starfish: counted
    /// out once.
    private func outLeft(_ id: String) {
        guard let m = moves.first(where: { $0.id == id }), m.out?.left == false else { return }
        update(id) { $0.out?.left = true }
        count(m, sign: -1)
    }

    /// Where a take-out as another token stands, asked with no key; true
    /// once its row is done. Its one-time address emptied says it went, and
    /// Tacit's relay says which way; with no word from the relay it is told
    /// as having left, never as the token it may not have become.
    private func lookOut(_ m: Move) async -> Bool {
        guard let o = m.out, !isBusy, !takeOutBusy else { return false }
        let numbered = !m.id.hasPrefix(Self.outPrefix) && !m.id.hasPrefix("local:")
        if !o.left, numbered, let s = try? await TacitEngine.shared.starfishStatus(id: m.id) {
            if s.status == "refused", !s.evicted { await refused(m); return true }
            if s.ok, s.status == "landed" { outLeft(m.id) }
        }
        guard let st = try? await TacitEngine.shared.starfishOutState(record: o.record),
              let have = TacitEngineWire.eth(st.have), moves.contains(where: { $0.id == m.id }) else { return false }
        if have > 0 {
            outLeft(m.id)
            update(m.id) { $0.out?.funded = true }
        }
        guard let now = moves.first(where: { $0.id == m.id }), let leg = now.out else { return true }
        let sold = Self.amountText(leg.sold, m.symbol)
        if have == 0, leg.left {
            let went: (title: String, body: String, kind: NotifyKind)? = switch st.relay {
            case "ran":
                (m.to.map { String(localized: "Sent \(sold) from Starfish to \($0) as \(leg.symbol)") } ?? String(localized: "Took \(sold) out of Starfish as \(leg.symbol)"),
                 m.to.map { String(localized: "\(sold) left Starfish for \($0) as \(leg.symbol)") } ?? String(localized: "\(sold) left Starfish for your account as \(leg.symbol)"),
                 m.to == nil ? .moveArrived : .moveSent)
            case "returned":
                (m.to.map { String(localized: "Sent \(sold) from Starfish to \($0)") } ?? String(localized: "Took \(sold) out of Starfish"),
                 String(localized: "The price moved, so your \(sold) arrived as \(m.symbol), not \(leg.symbol)"), .moveReturned)
            default:
                // No word from the relay: emptied after it was seen there, or
                // long past its time, when nothing can still be on its way.
                leg.funded || Date.now > leg.deadline.addingTimeInterval(3600) ? (m.to.map { String(localized: "Sent \(sold) from Starfish to \($0)") } ?? String(localized: "Took \(sold) out of Starfish"),
                              m.to.map { String(localized: "\(sold) left Starfish for \($0)") } ?? String(localized: "\(sold) left Starfish for your account"),
                              m.to == nil ? .moveArrived : .moveSent) : nil
            }
            guard let went else { return false }
            drop(m.id)
            landRow(id: m.id, title: went.title)
            await Notifications.outcome(went.kind, id: "starfish:" + m.id, place: "Starfish", body: went.body, mark: TacitAccount.name)
            return true
        }
        if have > 0, st.late {
            if leg.lateAt == nil { update(m.id) { $0.out?.lateAt = .now } }
            if let row = moves.first(where: { $0.id == m.id }), row.toldStuck != true, Self.canSendOn(row) {
                update(m.id) { $0.toldStuck = true }
                await Notifications.outcome(.needsYou, id: "starfish:late:" + m.id, place: "Starfish",
                                            body: String(localized: "Your \(sold) wasn't swapped. Open Casberi to send it as \(m.symbol)"), mark: TacitAccount.name)
            }
            return false
        }
        // Never answered by the leader, or never sent, and an hour past its
        // time with nothing on Ethereum: it never left.
        if !leg.left, !numbered, Date.now > leg.deadline.addingTimeInterval(3600) {
            drop(m.id)
            await Notifications.outcome(.moveFailed, id: "starfish:refused:" + m.id, place: "Starfish",
                                        body: String(localized: "Starfish didn't take it. Your \(sold) stayed where it was"), mark: TacitAccount.name)
            return true
        }
        return false
    }

    /// A take-out as another token, kept before the leader numbers it.
    nonisolated static let outPrefix = "out:"

    // MARK: - Through Ethereum (2026-12-21)

    /// **STARFISH CANNOT KEEP YOUR MONEY BY NOT ANSWERING.** Its leader
    /// lands a block in 5 to 20 minutes; a take-out or send still waiting
    /// after two hours, or one it never took, goes round it: your account
    /// queues the same proven spend on Ethereum, and an hour later
    /// Starfish's blocks must take it. The page says what it costs (an
    /// escrow for whoever lands it, never given back) and that Ethereum
    /// shows your account sent it. The same notes are spent either way, so
    /// it can never pay twice.
    static let stuckAfter: TimeInterval = 2 * 3600

    enum Forcing: Equatable {
        case idle
        case reading
        /// The escrow, and about what the send costs in gas, in ETH.
        case quoted(escrow: Double, network: Double)
        case sending
        case sent
        case failed(String)
    }

    private(set) var forcing: Forcing = .idle
    @ObservationIgnored private var forceTx: TacitEngineWire.StarfishTx?

    var forceBusy: Bool { forcing == .reading || forcing == .sending }

    func canForce(_ m: Move) -> Bool {
        guard m.kind == .takeOut || m.kind == .send || m.kind == .combine, m.forcedAt == nil, !m.landed, !m.refused else { return false }
        // One never answered for may yet be taken: asked about first.
        guard Date.now.timeIntervalSince(m.at) > (m.silent == true ? StarfishPosts.onTheRoad : Self.stuckAfter) else { return false }
        #if DEBUG
        if DemoMode.isActive || shows { return true }
        #endif
        return StarfishSpends.has(m.id)
    }

    /// Once per move, when it can go round the leader.
    private func tellStuck(_ m: Move) async {
        guard m.toldStuck != true, m.silent != true, canForce(m) else { return }
        update(m.id) { $0.toldStuck = true }
        await Notifications.outcome(.needsYou, id: "starfish:stuck:" + m.id, place: "Starfish",
                                    body: m.kind == .combine ? String(localized: "Combining your \(m.symbol) is stuck. You can send it through Ethereum")
                                        : String(localized: "\(Self.amountText(m.moved, m.symbol)) stuck in Starfish. Send it through Ethereum"),
                                    mark: TacitAccount.name)
    }

    // MARK: - Claim links (2026-12-21; owner: "make all these things possible")

    /// **SEND TO ANYONE, WITH A LINK.** Tacit's own gift: a private send to a
    /// one-time Starfish account whose keys are in the link, claimed on
    /// tacit.finance with no app. Only its number is kept, as Casberi's own
    /// claim links keep a counter: the link is made again from your
    /// co-signer's signature, and until it is claimed it can be taken back.
    struct Gift: Codable, Equatable, Identifiable {
        let n: Int
        let symbol: String
        /// What the link holds, without the send's own fee.
        let amount: Double
        let at: Date
        /// Whose keys number it. Another co-signer's would make another
        /// link, and read this one as empty.
        let coSigner: String
        /// Read holding its money once. Empty after that is claimed; empty
        /// before it is not, and is never said to be.
        var seen: Bool? = nil
        /// Taken back, and on its way.
        var back: Bool? = nil
        var id: Int { n }
    }

    enum GiftWork: Equatable {
        case idle
        case signing
        case reading
        case link(String)
        case taking
        case back
        case failed(String)
    }

    private(set) var gifts: [Gift] = {
        UserDefaults.standard.data(forKey: "tacit.starfish.gifts.v1").flatMap { try? JSONDecoder().decode([Gift].self, from: $0) } ?? []
    }() {
        didSet {
            guard !DemoMode.isActive, !shows, let data = try? JSONEncoder().encode(gifts) else { return }
            DefaultsWrite.set(data, forKey: "tacit.starfish.gifts.v1")
        }
    }
    /// The shown account's links: another co-signer's wait for their own.
    var myGifts: [Gift] {
        let mine = kept?.coSigner
        return gifts.filter { $0.coSigner == mine }
    }
    private(set) var giftWork: GiftWork = .idle
    /// The link just paid, to give; gone with its page.
    private(set) var giftLink: String?
    @ObservationIgnored private var takeOutGift: Gift?

    var giftBusy: Bool {
        switch giftWork {
        case .signing, .reading, .taking: true
        default: false
        }
    }

    func giftLine(_ g: Gift) -> String {
        if g.back == true { return String(localized: "Claim link · Coming back") }
        if g.seen == true { return String(localized: "Claim link · Not claimed yet") }
        if moves.contains(where: { $0.gift == g.n && !$0.landed }) { return String(localized: "Claim link · Being sent") }
        return String(localized: "Claim link")
    }

    private func updateGift(_ n: Int, _ change: (inout Gift) -> Void) {
        guard let i = gifts.firstIndex(where: { $0.n == n && $0.coSigner == kept?.coSigner }) else { return }
        change(&gifts[i])
    }

    /// What became of each link, on a read that already holds the keys.
    private func readGifts(root: [UInt8], coSigner: String) async {
        for g in gifts where g.coSigner == coSigner {
            guard let asset = Self.assets[g.symbol],
                  let s = try? await TacitEngine.shared.starfishGiftState(root: root, index: g.n, asset: asset),
                  let have = TacitEngineWire.tac(s.have), let coming = TacitEngineWire.tac(s.coming) else { continue }
            if have > 0 {
                if g.seen != true { updateGift(g.n) { $0.seen = true } }
            } else if coming == 0, g.seen != true, Date.now.timeIntervalSince(g.at) > 86_400, !moves.contains(where: { $0.gift == g.n }) {
                // Nothing on it, nothing on its way and no send of it left a
                // day on: it was never paid, or was claimed before a read saw it.
                gifts.removeAll { $0.n == g.n && $0.coSigner == g.coSigner }
            } else if coming == 0, g.seen == true {
                gifts.removeAll { $0.n == g.n }
                if g.back != true {
                    let amount = Self.amountText(g.amount, g.symbol)
                    await Notifications.outcome(.moveSent, id: "starfish:gift:\(g.n)", place: "Starfish",
                                                body: String(localized: "Your \(amount) link was claimed"), mark: TacitAccount.name)
                }
            }
        }
    }

    /// The link again: your co-signer once a sitting, nothing sent.
    func showGift(_ n: Int, coSigner: String) async {
        guard !DemoMode.isActive, !giftBusy, gifts.contains(where: { $0.n == n && $0.coSigner == coSigner.lowercased() }) else { return }
        guard !StarfishSwap.shared.busy else { giftWork = .failed(StarfishSwap.waitWords); return }
        giftWork = .signing
        do {
            let root = try await key(coSigner) {}
            giftWork = .reading
            giftWork = .link(try await TacitEngine.shared.starfishGiftLink(root: root, index: n))
        } catch {
            giftWork = error is CancellationError ? .idle : .failed(Self.takeOutWords(error))
        }
        stopEngineIfIdle()
    }

    /// Taken back: all it holds, less Starfish's fee, to your Starfish balance.
    func takeGiftBack(_ g: Gift, coSigner: String) async {
        guard !DemoMode.isActive, !giftBusy, g.coSigner == coSigner.lowercased(), let asset = Self.assets[g.symbol] else { return }
        guard !StarfishSwap.shared.busy else { giftWork = .failed(StarfishSwap.waitWords); return }
        giftWork = .signing
        do {
            let root = try await key(coSigner) {}
            giftWork = .taking
            _ = try await TacitEngine.shared.starfishGiftBack(root: root, index: g.n, asset: asset)
            updateGift(g.n) { $0.seen = true; $0.back = true }
            giftWork = .back
        } catch {
            giftWork = error is CancellationError ? .idle : .failed(Self.giftWords(error))
        }
        stopEngineIfIdle()
    }

    static func giftWords(_ error: Error) -> String {
        if let f = error as? TacitEngineWire.Failure, f.message.contains("nothing to claim") {
            return String(localized: "Nothing to take back: claimed, or still arriving")
        }
        return takeOutWords(error)
    }

    func endGift() {
        giftLink = nil
        if !giftBusy { giftWork = .idle }
    }

    /// The escrow, read from Starfish's contract. One that landed since is said.
    func quoteForce(_ m: Move) async {
        guard !forceBusy, canForce(m), let payload = StarfishSpends.read(m.id) else { return }
        forcing = .reading
        forceTx = nil
        do {
            if !m.id.hasPrefix("local:"), let s = try? await TacitEngine.shared.starfishStatus(id: m.id), s.ok, s.status == "landed" {
                forcing = .failed(String(localized: "It landed on its own"))
                await landed(m)
                return
            }
            let tx = try await TacitEngine.shared.starfishForceCall(payload: payload)
            // Starfish's contract, its queue, this very spend, and never
            // more than the most the contract asks (0.01 ETH).
            guard tx.to.lowercased() == Self.landing, tx.data.hasPrefix("0x4965c9d5"),
                  tx.data.contains(payload.dropFirst(payload.hasPrefix("0x") ? 2 : 0).lowercased()),
                  let escrow = TacitEngineWire.eth(tx.value), escrow > 0, escrow <= Decimal(string: "0.01")!,
                  let network = tx.network.flatMap(TacitEngineWire.eth) else {
                throw TacitEngineWire.Failure(name: "Unchecked", message: "not a queued spend")
            }
            forceTx = tx
            forcing = .quoted(escrow: NSDecimalNumber(decimal: escrow).doubleValue, network: NSDecimalNumber(decimal: network).doubleValue)
        } catch {
            privateLog("tacitEngine| starfish | force quote: %@", String(describing: error))
            forcing = .failed(Self.depositWords(error))
        }
    }

    /// Sent by your account after Face ID, run against Ethereum first.
    func force(_ m: Move) async {
        guard case .quoted = forcing, let tx = forceTx, let escrow = TacitEngineWire.eth(tx.value) else { return }
        forcing = .sending
        do {
            let result = try await YourAccountChain.privateCalls(
                [(to: tx.to, data: tx.data, value: NSDecimalNumber(decimal: escrow * pow(Decimal(10), 18)).stringValue)],
                on: YourAccountOp.ethereum, reason: String(localized: "Send through Ethereum"), stage: { _ in })
            if case .dryRun = result.outcome { throw TacitEngineWire.Failure(name: "Unchecked", message: "nothing was sent") }
            update(m.id) { $0.forcedAt = .now }
            // Ethereum has it now: what the leader knows of it holds nothing.
            if let name = StarfishSpends.read(m.id).flatMap(StarfishPosts.name) { StarfishPosts.forget(name) }
            forceTx = nil
            forcing = .sent
        } catch {
            forcing = error is CancellationError ? .idle : .failed(Self.depositWords(error))
        }
    }

    func endForce() {
        guard !forceBusy else { return }
        forcing = .idle
        forceTx = nil
        stopEngineIfIdle()
    }

    // MARK: - Add (2026-12-16; user: "Add Deposit too")

    /// Starfish's landing contract (beta), where an ETH deposit goes.
    static let landing = "0x000000000000001a8f86d612db457d7c0252a282"
    /// Tacit's zaps that buy a token with ETH and deposit it, in one
    /// transaction (`eth-swap`, 2026-12-17): TAC's, and DAI's and wstETH's.
    static let swapZapTAC = "0x00000231f50079db98acd691211f2c64acaa42b2"
    static let swapZap = "0x000000a04402bf4d29ba783fd385dfa1c7cfd836"

    enum Deposit: Equatable {
        case idle
        case signing
        case quoting
        /// What arrives and Tacit's fee, in the token; paying with ETH for
        /// another token, the most ETH it may cost.
        case quoted(arrives: Double, fee: Double, pays: Double?)
        case proving
        case sending
        case sent
        case failed(String)
    }

    private(set) var deposit: Deposit = .idle
    @ObservationIgnored private var depositUnits: UInt64 = 0
    @ObservationIgnored private var depositSymbol = "ETH"
    @ObservationIgnored private var payMaxWei: Decimal?
    /// The deposit of your own stablecoin or TAC quoted, any swap priced (`StarfishStables`);
    /// nil for ETH and what ETH buys.
    private(set) var stablePlan: StarfishStables.Plan?

    var depositBusy: Bool {
        switch deposit {
        case .signing, .quoting, .proving, .sending: true
        default: false
        }
    }

    /// Your co-signer opens the account (once a sitting), then Tacit's
    /// wallet reads it and states its fee, and for TAC, DAI or wstETH the
    /// most ETH it may cost. Nothing is proved or sent. `ethHeld`: your
    /// account's ETH, so a deposit over it stops here.
    func quoteDeposit(symbol: String, amount: Double, coSigner: String, ethHeld: Double?) async {
        guard !DemoMode.isActive, !depositBusy, let owner = YourAccountKey.address, let asset = Self.assets[symbol],
              amount > 0, let units = UInt64(exactly: (amount * 1e8).rounded(.down)), units > 0 else { return }
        guard !StarfishSwap.shared.busy else { deposit = .failed(StarfishSwap.waitWords); return }
        await TacitEngine.shared.starfishDepositCancel()
        stablePlan = nil
        await readTerms()
        if let stop = roomStop(symbol, amount: amount) { deposit = .failed(stop); return }
        if symbol == "ETH", let ethHeld, amount > ethHeld {
            deposit = .failed(String(localized: "More than the \(Self.amountText(ethHeld, "ETH")) in your account"))
            return
        }
        do {
            deposit = .signing
            let root = try await key(coSigner) {}
            deposit = .quoting
            let q = try await TacitEngine.shared.starfishDepositStart(root: root, owner: owner, units: units, asset: asset)
            guard let fee = TacitEngineWire.tac(q.fee) else {
                throw TacitEngineWire.Failure(name: "BadReply", message: "the quote could not be read")
            }
            let feeAmount = NSDecimalNumber(decimal: fee).doubleValue
            depositUnits = units
            depositSymbol = symbol
            if symbol == "ETH" {
                guard let a = TacitEngineWire.tac(q.amount), a * pow(Decimal(10), 8) == Decimal(units) else {
                    throw TacitEngineWire.Failure(name: "BadReply", message: "the quote could not be read")
                }
                payMaxWei = nil
                deposit = .quoted(arrives: max(0, Double(units) / 1e8 - feeAmount), fee: feeAmount, pays: nil)
            } else {
                // Paying with ETH, the amount asked for is what lands; the
                // fee is bought on top, inside the most it may cost.
                guard let maxHex = q.payMax, let wei = TacitEngineWire.eth(maxHex).map({ $0 * pow(Decimal(10), 18) }), wei > 0 else {
                    throw TacitEngineWire.Failure(name: "BadReply", message: "the price could not be read")
                }
                let pays = NSDecimalNumber(decimal: wei / pow(Decimal(10), 18)).doubleValue
                if let ethHeld, pays > ethHeld {
                    await TacitEngine.shared.starfishDepositCancel()
                    deposit = .failed(String(localized: "It costs up to \(Self.amountText(pays, "ETH")), more than your account has"))
                    return
                }
                payMaxWei = wei
                deposit = .quoted(arrives: Double(units) / 1e8, fee: feeAmount, pays: pays)
            }
        } catch is CancellationError {
            deposit = .idle
        } catch {
            deposit = .failed(Self.depositWords(error))
        }
    }

    /// The same, paid with a stablecoin of yours: its pools are priced first,
    /// and the deposit is what they pay at the least. Or with TAC of yours,
    /// which goes in as it is. `held`: what your
    /// account holds of it, in base units.
    func quoteDeposit(paying pay: StarfishStables.Pay, amount: Double, coSigner: String, held: UInt128?) async {
        guard !DemoMode.isActive, !depositBusy, let owner = YourAccountKey.address, let asset = Self.assets[pay.enters],
              var raw = StarfishStables.raw(amount, pay) else { return }
        guard !StarfishSwap.shared.busy else { deposit = .failed(StarfishSwap.waitWords); return }
        await TacitEngine.shared.starfishDepositCancel()
        stablePlan = nil
        if let held, raw > held {
            // Max is typed as a rounded figure: a hair over is all of it.
            guard Double(raw - held) < Double(held) * 1e-9 else { deposit = .failed(String(localized: "More than you have")); return }
            raw = held
        }
        do {
            deposit = .quoting
            await readTerms()
            if pay == StarfishStables.ownTAC, let ask = SafeABI.hexBytes(StarfishStables.askTAC) {
                let token = try await YourAccountChain.ethCall(YourAccountOp.ethereum, to: Self.landing, data: ask)
                guard StarfishStables.isTAC(token) else {
                    deposit = .failed(String(localized: "Starfish no longer takes this TAC"))
                    return
                }
            }
            let plan = try await StarfishStables.plan(pay, raw: raw) { to, data in
                guard let bytes = SafeABI.hexBytes(data) else { throw StarfishStables.Stop.unread }
                return try await YourAccountChain.ethCall(YourAccountOp.ethereum, to: to, data: bytes)
            }
            if let stop = roomStop(pay.enters, amount: Double(plan.units) / 1e8) { deposit = .failed(stop); return }
            deposit = .signing
            let root = try await key(coSigner) {}
            deposit = .quoting
            let q = try await TacitEngine.shared.starfishDepositStart(root: root, owner: owner, units: plan.units, asset: asset, own: true)
            guard let fee = TacitEngineWire.tac(q.fee), let a = TacitEngineWire.tac(q.amount), a * pow(Decimal(10), 8) == Decimal(plan.units) else {
                throw TacitEngineWire.Failure(name: "BadReply", message: "the quote could not be read")
            }
            let feeAmount = NSDecimalNumber(decimal: fee).doubleValue
            depositUnits = plan.units
            depositSymbol = pay.enters
            payMaxWei = nil
            stablePlan = plan
            deposit = .quoted(arrives: max(0, Double(plan.units) / 1e8 - feeAmount), fee: feeAmount, pays: nil)
        } catch is CancellationError {
            deposit = .idle
        } catch let stop as StarfishStables.Stop {
            let why = switch stop {
            case .thin: String(localized: "\(pay.symbol) isn't trading close enough to a dollar right now")
            case .small: String(localized: "Add more than the fee")
            case .unread: String(localized: "No price for that right now. Try another amount")
            }
            deposit = .failed(why)
        } catch {
            deposit = .failed(Self.depositWords(error))
        }
    }

    /// Hold to send: Tacit's wallet proves the deposit and hands it to
    /// Starfish's leader, then your account sends its one transaction, run
    /// against Ethereum first and signed with Face ID. The transaction is
    /// held to its contract and to what was quoted: exactly the ETH, or at
    /// most the ETH a token may cost.
    func sendDeposit() async {
        guard case .quoted(let arrives, _, _) = deposit, depositUnits > 0 else { return }
        let units = depositUnits, symbol = depositSymbol, plan = stablePlan
        deposit = .proving
        var handed = false
        do {
            let tx = try await TacitEngine.shared.starfishDepositGo()
            handed = true
            guard let value = TacitEngineWire.eth(tx.value).map({ $0 * pow(Decimal(10), 18) }),
                  tx.data.hasPrefix("0x"), tx.data.count > 10 else {
                throw TacitEngineWire.Failure(name: "Unchecked", message: "the deposit is not the one quoted")
            }
            let to = tx.to.lowercased()
            var calls = [(to: tx.to, data: tx.data, value: NSDecimalNumber(decimal: value).stringValue)]
            if let plan {
                // Held to Starfish's contract and to this very deposit, then
                // written into the one operation with its swap.
                guard let owner = YourAccountKey.address, plan.units == units, to == Self.landing, value == 0,
                      StarfishStables.matches(tx.data, plan: plan, account: owner) else {
                    throw TacitEngineWire.Failure(name: "Unchecked", message: "the deposit is not the one quoted")
                }
                calls = StarfishStables.calls(plan, account: owner, deposit: .init(to: to, data: tx.data)).map { (to: $0.to, data: $0.data, value: "0") }
            } else if symbol == "ETH" {
                guard to == Self.landing, value == Decimal(units) * pow(Decimal(10), 10) else {
                    throw TacitEngineWire.Failure(name: "Unchecked", message: "the deposit is not the one quoted")
                }
            } else {
                guard to == (symbol == "TAC" ? Self.swapZapTAC : Self.swapZap), let most = payMaxWei, value <= most else {
                    throw TacitEngineWire.Failure(name: "Unchecked", message: "the deposit is not the one quoted")
                }
            }
            // Without its id at the leader and its reclaim record, a refused
            // deposit could never be seen or got back: not sent.
            guard tx.id?.isEmpty == false, tx.reclaim != nil else {
                throw TacitEngineWire.Failure(name: "Unchecked", message: "the deposit has no record to follow")
            }
            deposit = .sending
            // Kept before it goes: the reclaim is the only way back for a
            // deposit Starfish refuses, and an app closed mid-send lost it.
            let id = tx.id ?? ""
            add(Move(id: id, kind: .add, symbol: symbol, amount: arrives, at: .now, reclaim: tx.reclaim))
            let result: YourAccountChain.Sent
            do {
                result = try await YourAccountChain.privateCalls(
                    calls,
                    on: YourAccountOp.ethereum, reason: String(localized: "Deposit in Starfish"), stage: { _ in })
            } catch let failure as YourAccountChain.Failure where failure.afterSending {
                throw failure
            } catch {
                drop(id)
                throw error
            }
            switch result.outcome {
            case .dryRun:
                drop(id)
                throw TacitEngineWire.Failure(name: "Unchecked", message: "nothing was sent")
            case .landed(let transaction, _):
                await TacitEngine.shared.starfishDepositSent(hash: transaction ?? "sent", error: nil)
            case .pending:
                await TacitEngine.shared.starfishDepositSent(hash: "sent", error: nil)
            }
            deposit = .sent
        } catch {
            if handed { await TacitEngine.shared.starfishDepositSent(hash: nil, error: String(describing: error)) }
            else { await TacitEngine.shared.starfishDepositCancel() }
            deposit = error is CancellationError ? .idle : .failed(Self.depositWords(error))
        }
    }

    /// A new amount: the quote goes, the opened account stays.
    func dropQuotes() {
        if depositBusy || takeOutBusy || combineBusy { return }
        if case .quoted = deposit { deposit = .idle }
        if case .failed = deposit { deposit = .idle }
        stablePlan = nil
        if case .quoted = takeOut { takeOut = .idle }
        if case .failed = takeOut { takeOut = .idle }
        takeOutFits = nil
        takeOutAs = nil
        takeOutLeg = nil
        if !combineBusy { canCombine = false; combining = .idle }
        Task { await TacitEngine.shared.starfishDepositCancel() }
    }

    /// The page put away: a quote not sent is dropped. The key stays for
    /// the sitting.
    func endDeposit() {
        depositUnits = 0
        if depositBusy { return }
        stablePlan = nil
        deposit = .idle
        Task { await TacitEngine.shared.starfishDepositCancel(); stopEngineIfIdle() }
    }

    // MARK: - Take out and send (2026-12-16; user: "so we have a full loop")

    /// Starfish's asset numbers, as Tacit's wallet counts them.
    static let assets: [String: Int] = ["ETH": 1, "TAC": 2, "DAI": 3, "wstETH": 4]
    static let order = ["ETH", "TAC", "DAI", "wstETH"]
    static func symbol(_ asset: Int) -> String? { assets.first { $0.value == asset }?.key }

    private(set) var takeOut: Deposit = .idle
    /// After a quote over what you hold with the fee: the most that fits.
    private(set) var takeOutFits: Double?
    /// The last quote stopped at two pieces: combining them is offered.
    private(set) var canCombine = false
    @ObservationIgnored private var takeOutTo: String?
    /// Whether it stays inside Starfish: a private send, never an exit.
    @ObservationIgnored private var takeOutInside = false
    /// As another token: what the page shows, and the row's leg to be.
    struct OutQuote: Equatable {
        let symbol: String
        /// About what arrives, and the least, in that token.
        let gets: Double
        let atLeast: Double
        /// What Tacit's relay takes to trade it, in the token that leaves.
        let runs: Double
        /// How far under the market it pays; nil with no price to check by.
        let under: Double?
    }
    private(set) var takeOutAs: OutQuote?
    @ObservationIgnored private var takeOutLeg: (escrow: String, leg: OutLeg)?
    /// The token being taken out, so a failure behind the sheet reopens it.
    @ObservationIgnored private(set) var takeOutSymbol: String?
    /// Closes the sheet once proving starts; nil where it stays.
    @ObservationIgnored var onAway: (() -> Void)?
    @ObservationIgnored private var takeOutAmount: Double = 0
    @ObservationIgnored private var takeOutFee: Double = 0

    var takeOutBusy: Bool {
        switch takeOut {
        case .signing, .quoting, .proving, .sending: true
        default: false
        }
    }

    /// Whether `text` names a Starfish account a private send can pay: a
    /// whole `tacit2:` address, or a .wei, .gwei or .eth name whose owner put
    /// a Starfish address on it (Tacit's wallet reads it on two nodes).
    nonisolated static func isStarfishAddress(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return t.range(of: "^tacit2:[0-9a-f]{64}$", options: .regularExpression) != nil
            || t.range(of: "^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.(wei|gwei|eth)$", options: .regularExpression) != nil
    }

    /// Your co-signer opens the account (once a sitting), then Tacit's
    /// wallet states the fee and what arrives. Nothing is proved. `to` nil
    /// is your public account; a `tacit2:` address or .wei name is a
    /// private send that never leaves Starfish.
    ///
    /// `address`: someone else's Ethereum address, an exit to them. `out`:
    /// the token it arrives as, traded on its way out (an exit only).
    func quoteTakeOut(symbol: String, amount: Double, to: String? = nil, address: String? = nil, out: OutToken? = nil, gift: Bool = false, coSigner: String) async {
        guard !DemoMode.isActive, !takeOutBusy, !combineBusy, let mine = YourAccountKey.address, let asset = Self.assets[symbol],
              amount > 0, let units = UInt64(exactly: (amount * 1e8).rounded(.down)), units > 0 else { return }
        let payee = (to ?? address).map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() } ?? mine
        guard !StarfishSwap.shared.busy else { takeOut = .failed(StarfishSwap.waitWords); return }
        if to != nil, !Self.isStarfishAddress(payee) { takeOut = .failed(String(localized: "That isn't a Starfish address")); return }
        if to == nil, address != nil, !TacitPermit.isAddress(payee) { takeOut = .failed(String(localized: "That isn't an Ethereum address")); return }
        if out != nil, to != nil || gift || !Self.takesOutAs(symbol).contains(where: { $0 == out }) {
            takeOut = .failed(String(localized: "\(symbol) can't be taken out as that"))
            return
        }
        await TacitEngine.shared.starfishDepositCancel()
        canCombine = false
        takeOutAs = nil
        takeOutLeg = nil
        do {
            takeOut = .signing
            let root = try await key(coSigner) {}
            takeOut = .quoting
            try await clearToSend()
            if out != nil { await readTerms() }
            // As another token Starfish's fee is held to the most the page
            // says, as its swap's is.
            let most = out == nil ? 0 : (terms?.spend[symbol] ?? 0) * 1.25
            if out != nil, most <= 0 { throw TacitEngineWire.Failure(name: "BadReply", message: "Starfish's fee could not be read") }
            let q = try await TacitEngine.shared.starfishExitStart(root: root, asset: asset, units: units, to: payee, gift: gift,
                                                                   out: out.map { .init(token: $0.contract, symbol: $0.symbol, decimals: $0.decimals) },
                                                                   maxFee: out == nil ? nil : UInt64((most * 1e8).rounded(.up)))
            // Two sends before the first lands would share one link. One the
            // leader never took is tried again under its own number.
            if gift, let n = q.gift, gifts.contains(where: { $0.n == n && $0.coSigner == coSigner.lowercased() }),
               await !linkIsFree(n, asset: asset, root: root) {
                throw TacitEngineWire.Failure(name: "Waiting", message: "an earlier link is still landing")
            }
            guard let fee = TacitEngineWire.tac(q.fee), let arrives = TacitEngineWire.tac(q.arrives) else {
                throw TacitEngineWire.Failure(name: "BadReply", message: "the quote could not be read")
            }
            // As another token the wallet states no fee before it proves:
            // the most Starfish may take, as its swap page says it.
            let feeAmount = out == nil ? NSDecimalNumber(decimal: fee).doubleValue : most
            if let out {
                guard let gets = Self.base(q.gets, decimals: out.decimals), let floor = Self.base(q.floor, decimals: out.decimals), floor > 0,
                      let runs = q.bounty.flatMap(TacitEngineWire.eth).map({ NSDecimalNumber(decimal: $0).doubleValue }),
                      let escrow = q.escrow?.lowercased(), TacitPermit.isAddress(escrow), let deadline = q.deadline, feeAmount > 0 else {
                    throw TacitEngineWire.Failure(name: "BadReply", message: "the quote could not be read")
                }
                let sold = Double(units) / 1e8
                let under: Double? = {
                    guard let a = Self.price(symbol), let b = Self.outPrice(out.symbol), a > 0, b > 0, sold > runs else { return nil }
                    return 1 - (gets * b) / ((sold - runs) * a)
                }()
                if (under ?? 0) > SwapPriceCheck.refusesPast {
                    await TacitEngine.shared.starfishDepositCancel()
                    takeOut = .failed(String(localized: "The price is too far under the market. Try a smaller amount"))
                    return
                }
                takeOutAs = OutQuote(symbol: out.symbol, gets: gets, atLeast: floor, runs: runs, under: under)
                takeOutLeg = (escrow, OutLeg(symbol: out.symbol, least: floor, sold: sold, deadline: Date(timeIntervalSince1970: deadline), record: ""))
            }
            // Tacit's fee leaves on top of the amount (measured 2026-12-16:
            // 0.01 ETH out quoted 0.00999 arriving and 0.00016 ETH fee).
            let held = held(symbol)
            takeOutFits = nil
            // Whoever claims it pays Starfish's fee out of what it holds.
            if gift, Double(units) / 1e8 < feeAmount * 3 {
                await TacitEngine.shared.starfishDepositCancel()
                takeOut = .failed(String(localized: "A link needs at least \(Self.amountText(feeAmount * 3, symbol)), since claiming it has a fee too"))
                return
            }
            guard Double(units) / 1e8 + feeAmount <= held + 1e-9 else {
                await TacitEngine.shared.starfishDepositCancel()
                let fits = (held - feeAmount * 1.05) * 1e8
                takeOutFits = fits > 0 ? fits.rounded(.down) / 1e8 : nil
                takeOut = .failed(String(localized: "Leave room for the \(Self.amountText(feeAmount, symbol)) fee"))
                return
            }
            takeOutTo = to == nil && address == nil ? nil : payee
            takeOutInside = to != nil
            takeOutGift = gift ? q.gift.map { Gift(n: $0, symbol: symbol, amount: Double(units) / 1e8, at: .now, coSigner: coSigner.lowercased()) } : nil
            if gift, takeOutGift == nil { throw TacitEngineWire.Failure(name: "BadReply", message: "the link has no number") }
            takeOutAmount = Double(units) / 1e8 + feeAmount
            takeOutFee = feeAmount
            takeOut = .quoted(arrives: NSDecimalNumber(decimal: arrives).doubleValue, fee: feeAmount, pays: nil)
        } catch is CancellationError {
            takeOut = .idle
        } catch let f as TacitEngineWire.Failure where f.name == "TwoNotes" {
            // Two pieces of what you hold go at once: offered, the rest after.
            guard let most = TacitEngineWire.tac(f.message).map({ NSDecimalNumber(decimal: $0).doubleValue }), most > 0 else {
                takeOut = .failed(Self.takeOutWords(f))
                return
            }
            takeOutFits = most
            canCombine = true
            takeOut = .failed(String(localized: "Up to \(Self.amountText(most, symbol)) goes at once. Take the rest after it lands"))
        } catch let f as TacitEngineWire.Failure where out != nil && ["Small", "Thin", "NoPrice"].contains(f.name) {
            takeOut = .failed(f.name == "Small" ? String(localized: "Too little to swap: its fees would take most of it")
                : f.name == "Thin" ? String(localized: "The price is too far under the market. Try a smaller amount")
                : String(localized: "There's no price for \(out?.symbol ?? "") right now"))
        } catch {
            takeOut = .failed(out == nil ? Self.takeOutWords(error) : StarfishSwap.words(error))
        }
    }

    /// Hold: proved here and handed to Starfish's leader; the block that
    /// takes it pays your account, or the other Starfish account. Nothing to
    /// sign with Face ID.
    ///
    /// **THE PROOF GOES ON BEHIND THE SHEET (user, 2026-12-20: "this proving
    /// step should be happening in the background").** From the hold nobody
    /// is asked for anything, so the sheet closes and the shell's capsule
    /// says the rest, as Tacit's own send does (`TacitOut.tell`). A failure
    /// opens Take out again with its reason.
    func sendTakeOut(symbol: String) async {
        guard case .quoted = takeOut else { return }
        takeOutSymbol = symbol
        takeOut = .proving
        let gift = takeOutGift
        giftLink = nil
        // Its number is kept before anything leaves: with it the link, and
        // the money on it, can always be made again.
        let giftsBefore = gifts
        if let gift { gifts.removeAll { $0.n == gift.n && $0.coSigner == gift.coSigner }; gifts.append(gift) }
        let steps = PrivateSendSteps.shared
        // Never over another move's run in its own page.
        var away = false
        // A link is given on this page once it is paid, so the page stays.
        if gift == nil, steps.run?.isRunning != true {
            steps.forget(.move)
            steps.begin(.move, plan: Self.takeOutPlan, quiet: true)
            away = steps.sendAway(from: .starfishOut,
                                  landed: takeOutTo == nil ? String(localized: "Back in your account")
                                                           : String(localized: "Sent from Starfish"))
            if away { onAway?() }
        }
        // As another token: its row, kept before anyone hears of it.
        var early: String?
        let began = Date.now
        var rowed = false
        do {
            var posted = try await TacitEngine.shared.starfishExitGo()
            var leg: OutLeg?
            if let (escrow, quoted) = takeOutLeg {
                guard let record = posted.record, record.lowercased().contains(escrow) else {
                    throw TacitEngineWire.Failure(name: "BadReply", message: "the take-out's terms did not come back")
                }
                let kept = OutLeg(symbol: quoted.symbol, least: quoted.least, sold: quoted.sold, deadline: quoted.deadline, record: record)
                leg = kept
                let row = Self.outPrefix + escrow
                following.insert(row)
                add(Move(id: row, kind: .takeOut, symbol: symbol, amount: takeOutAmount, at: .now, fee: takeOutFee, to: takeOutTo.map { AddressTail.short($0) }, out: kept))
                early = row
                posted = try await TacitEngine.shared.starfishExitPost()
            }
            let id = posted.id.isEmpty ? early ?? "local:" + UUID().uuidString : posted.id
            // Kept before the row that needs it, and whatever comes next.
            let kept = posted.payload.map { StarfishSpends.keep($0, id: id) } ?? false
            let silent = posted.silent == true
            let untaken = moves.filter { $0.silent == true && $0.forcedAt == nil && $0.symbol == symbol }
            if !silent { following.insert(id) }
            if !silent || kept {
                add(Move(id: id, kind: !takeOutInside && gift == nil ? .takeOut : .send, symbol: symbol, amount: takeOutAmount, at: .now, fee: takeOutFee,
                         to: takeOutTo.map { AddressTail.short($0) }, silent: silent ? true : nil, gift: gift?.n, out: leg))
                rowed = true
                // The leader's number is its row now.
                if let early, early != id { following.remove(early); drop(early) }
            }
            if let early { following.remove(early) }
            // This one spends the notes of any the leader never took. A link
            // goes with its send only once it reads as holding nothing: the
            // leader may have taken it and not said so.
            for old in untaken where old.id != id {
                drop(old.id)
                if let n = old.gift, n != gift?.n, let asset = Self.assets[symbol], await linkHolds(n, asset: asset, root: root) == false {
                    gifts.removeAll { $0.n == n && $0.coSigner == self.kept?.coSigner }
                }
            }
            if silent { throw TacitEngineWire.Failure(name: "Silent", message: "Starfish's leader did not answer") }
            await followTaken(id, payload: posted.payload)
            if away {
                steps.mark(.sent, from: .starfishOut)
                steps.finish(from: .starfishOut)
                // Its sheet is gone: the next one opens fresh.
                takeOut = .idle
                stopEngineIfIdle()
            } else {
                giftLink = posted.link
                takeOut = .sent
            }
        } catch {
            let cancelled = error is CancellationError
            // Only a refusal says nothing left. A page that stopped, or a
            // leader that did not answer, may have let it go: a link keeps
            // its number, and nobody is told that nothing was sent.
            // It left, and nobody has answered for it, whatever the page says.
            let left = StarfishPosts.last.flatMap { l in l.at >= began && StarfishPosts.posts.contains { $0.name == l.name } ? l.payload : nil }
            let unheard = left != nil || !cancelled && ((error as? TacitEngineWire.Failure)?.name == "Silent" || !StarfishSwap.refused(error))
            // The page that made it is gone: its row and proof are kept here.
            if let left, !rowed {
                let id = early ?? "local:" + UUID().uuidString
                if StarfishSpends.keep(left, id: id) {
                    if early != nil { update(id) { $0.silent = true } } else {
                        add(Move(id: id, kind: !takeOutInside && gift == nil ? .takeOut : .send, symbol: symbol, amount: takeOutAmount, at: .now, fee: takeOutFee,
                                 to: takeOutTo.map { AddressTail.short($0) }, silent: true, gift: gift?.n))
                    }
                }
            }
            if gift != nil, !unheard { gifts = giftsBefore }
            // Refused: nothing left, so its early row goes. Unheard, it
            // stands and is asked after by what its address holds.
            if let early {
                following.remove(early)
                if !unheard { drop(early) } else if let m = moves.first(where: { $0.id == early }) { watch(m) }
            }
            await TacitEngine.shared.starfishDepositCancel()
            let words = takeOutLeg == nil ? Self.takeOutWords(error) : StarfishSwap.words(error)
            if away {
                if unheard { steps.mark(.sent, from: .starfishOut) }
                if !cancelled { steps.fail(words, from: .starfishOut, nothingMoved: !unheard) }
                else { steps.clearAway() }
                takeOut = .idle
                stopEngineIfIdle()
            } else {
                takeOut = cancelled ? .idle : .failed(unheard ? MoveFailure.words(words, moved: .maybe) : words)
            }
        }
    }

    // MARK: - A send nobody answered for (`StarfishPosts`)

    /// Nothing more leaves Starfish until it is known what became of the last
    /// send: it may have gone, and the next would pay with other money.
    func clearToSend() async throws {
        guard !StarfishPosts.posts.isEmpty else { return }
        await askAfterPosts()
        guard StarfishPosts.posts.isEmpty else { throw TacitEngineWire.Failure(name: "Held", message: "the last send is not answered for") }
    }

    private static func ask(_ post: StarfishPosts.Post) async -> StarfishPosts.Fate {
        guard let s = try? await TacitEngine.shared.starfishStatus(id: post.name) else { return .unknown }
        return StarfishPosts.fate(http: s.http, status: s.status, evicted: s.evicted, at: post.at)
    }

    func askAfterPosts(_ ask: (StarfishPosts.Post) async -> StarfishPosts.Fate = TacitStarfish.ask) async {
        await StarfishPosts.settle(ask: ask, told: { post, fate in
            guard var m = moves.first(where: { $0.silent == true && $0.forcedAt == nil && StarfishSpends.read($0.id).flatMap(StarfishPosts.name) == post.name }) else { return }
            guard fate == .taken else { await refused(m); return }
            // Only the answer was lost: its row goes on under the leader's number.
            let old = m.id
            if let payload = StarfishSpends.read(old) { StarfishSpends.keep(payload, id: post.name) }
            m.id = post.name
            m.silent = nil
            add(m)
            drop(old)
        })
    }

    /// Whether link `n` holds money or has some on its way; nil when it
    /// can't be read.
    private func linkHolds(_ n: Int, asset: Int, root: [UInt8]) async -> Bool? {
        guard let s = try? await TacitEngine.shared.starfishGiftState(root: root, index: n, asset: asset),
              let have = TacitEngineWire.tac(s.have), let coming = TacitEngineWire.tac(s.coming) else { return nil }
        return have > 0 || coming > 0
    }

    /// Whether link `n`, given before, can be paid again. A send that stands
    /// is waited for. One the leader never answered, or that stopped before
    /// it could, may have been taken all the same, so the link is asked.
    private func linkIsFree(_ n: Int, asset: Int, root: [UInt8]) async -> Bool {
        if moves.contains(where: { $0.gift == n && ($0.silent != true || $0.forcedAt != nil) }) { return false }
        let holds = await linkHolds(n, asset: asset, root: root)
        return moves.contains { $0.gift == n } ? holds != true : holds == false
    }

    /// Waits for the block that takes it, its row kept by now. A leader that
    /// lost it is handed it again and may number it anew: the row follows.
    /// Only then is it watched from here.
    private func followTaken(_ id: String, payload: String?) async {
        let seen = await TacitEngine.shared.starfishExitSeen()
        following.remove(id)
        guard var m = moves.first(where: { $0.id == id }) else { return }
        guard let now = seen, now != id else { watch(m); return }
        // The new row first: a proof no row names is not kept.
        if let payload { StarfishSpends.keep(payload, id: now) }
        m.id = now
        add(m)
        drop(id)
    }

    // MARK: - Combining (2026-12-23; owner: "do 1, 2, 3")

    /// **WHAT CAME IN SMALL GOES OUT WHOLE.** Starfish spends two pieces of a
    /// token at a time, so money that arrived in many parts leaves in parts.
    /// Tacit's own `combine` makes the two largest one, for one fee, and it is
    /// offered where the limit is met. `quoted`: what the two make.
    private(set) var combining: Deposit = .idle
    /// Which token it is about: another's page never shows it.
    private(set) var combineSymbol = "ETH"
    /// What was reviewed, still shown while it is proved.
    private(set) var combineQuote: (makes: Double, fee: Double)?
    /// Its page was put away while it worked.
    @ObservationIgnored private var combineLeft = false

    func combining(_ symbol: String) -> Deposit { symbol == combineSymbol ? combining : .idle }

    var combineBusy: Bool {
        switch combining {
        case .signing, .quoting, .proving, .sending: true
        default: false
        }
    }

    func quoteCombine(symbol: String, coSigner: String) async {
        guard !DemoMode.isActive, !combineBusy, !takeOutBusy, let asset = Self.assets[symbol] else { return }
        combineSymbol = symbol
        combineLeft = false
        combineQuote = nil
        guard !StarfishSwap.shared.busy else { combining = .failed(StarfishSwap.waitWords); return }
        combining = .signing
        await TacitEngine.shared.starfishDepositCancel()
        do {
            let root = try await key(coSigner) {}
            combining = .quoting
            try await clearToSend()
            let q = try await TacitEngine.shared.starfishCombineStart(root: root, asset: asset)
            guard let amount = TacitEngineWire.tac(q.amount), let fee = TacitEngineWire.tac(q.fee) else {
                throw TacitEngineWire.Failure(name: "BadReply", message: "the quote could not be read")
            }
            let makes = NSDecimalNumber(decimal: amount).doubleValue, costs = NSDecimalNumber(decimal: fee).doubleValue
            combineQuote = (makes, costs)
            combining = .quoted(arrives: makes, fee: costs, pays: nil)
        } catch is CancellationError {
            combining = .idle
        } catch {
            combining = .failed(Self.takeOutWords(error))
        }
        if combineLeft { combining = .idle; endTakeOut() }
    }

    /// Hold: proved here and handed to Starfish's leader. It stays yours and
    /// stays private; only the fee leaves.
    func sendCombine() async {
        guard case .quoted(_, let fee, _) = combining else { return }
        combining = .proving
        do {
            let posted = try await TacitEngine.shared.starfishExitGo()
            let id = posted.id.isEmpty ? "local:" + UUID().uuidString : posted.id
            let kept = posted.payload.map { StarfishSpends.keep($0, id: id) } ?? false
            // One the leader never took is left standing: it may spend other
            // pieces than these, and its proof is the only way to send it.
            let silent = posted.silent == true
            if !silent { following.insert(id) }
            if !silent || kept {
                add(Move(id: id, kind: .combine, symbol: combineSymbol, amount: fee, at: .now, silent: silent ? true : nil))
            }
            if silent { throw TacitEngineWire.Failure(name: "Silent", message: "Starfish's leader did not answer") }
            await followTaken(id, payload: posted.payload)
            combining = .sent
        } catch {
            await TacitEngine.shared.starfishDepositCancel()
            let words = Self.takeOutWords(error)
            combining = error is CancellationError ? .idle
                : .failed((error as? TacitEngineWire.Failure)?.name == "Silent" ? MoveFailure.words(words, moved: .maybe) : words)
        }
        if combineLeft { combining = .idle; canCombine = false }
        stopEngineIfIdle()
    }

    /// Proving, then handing it to Starfish's leader.
    @MainActor static var takeOutPlan: PrivateSendSteps.Plan {
        PrivateSendSteps.Plan(steps: [
            .proving,
            PrivateSendSteps.Step(key: .sent, running: String(localized: "Handing to Starfish"),
                                  done: String(localized: "Handed to Starfish")),
        ])
    }

    /// A token's base units, 0x-hex, as a figure.
    nonisolated static func base(_ hex: String?, decimals: Int) -> Double? {
        guard let hex, decimals >= 0, decimals <= 36, let v = TacitEngineWire.eth(hex) else { return nil }
        return NSDecimalNumber(decimal: v * pow(Decimal(10), 18) / pow(Decimal(10), decimals)).doubleValue
    }

    /// A price for a token a take-out arrives as: a dollar for the dollar
    /// tokens, Starfish's own for wstETH and TAC, none for the rest.
    static func outPrice(_ symbol: String) -> Double? {
        switch symbol {
        case "USDC", "USDT", "DAI": 1
        case "wstETH", "TAC": price(symbol)
        default: nil
        }
    }

    static func amountText(_ v: Double, _ symbol: String) -> String {
        "\(v.formatted(.number.precision(.significantDigits(1...4)))) \(symbol)"
    }

    func endTakeOut() {
        if combineBusy { combineLeft = true }
        if takeOutBusy || combineBusy { return }
        takeOut = .idle
        takeOutFits = nil
        takeOutAs = nil
        takeOutLeg = nil
        canCombine = false
        combining = .idle
        giftLink = nil
        Task { await TacitEngine.shared.starfishDepositCancel(); stopEngineIfIdle() }
    }

    /// A deposit's failure in plain words, as Tacit's own.
    static func depositWords(_ error: Error) -> String {
        if let f = error as? TacitEngineWire.Failure {
            switch f.name {
            case "Tor": return String(localized: "Tor could not connect")
            case "Unchecked": return String(localized: "This deposit could not be checked, so nothing was sent")
            default: break
            }
            if f.message.contains("cap") { return String(localized: "Starfish is full for that token right now") }
            if f.message.contains("node fee") { return String(localized: "Add more than the fee") }
            if let least = feeLeast(f.message) { return String(localized: "The fee is too big for that amount. Use at least \(least)") }
            if feeRefused(f.message) { return String(localized: "The fee is too big for that amount. Try a larger one") }
            if f.message.contains("no ETH price") || f.message.contains("price moved") { return String(localized: "No price for that right now. Try another amount") }
        }
        return unnamedWords(error)
    }

    /// **WHAT STARFISH SAID, NEVER THE CATCH-ALL (owner, 2026-12-19: "it just
    /// goes in circles").** "Tacit could not be read" hid why a take-out
    /// stopped. Tacit's wallet states its refusals in sentences, so an error
    /// nothing here names is shown as it said it, and logged.
    static func unnamedWords(_ error: Error) -> String {
        let said = TacitAccount.words(error)
        guard said == String(localized: "Tacit could not be read"), let f = error as? TacitEngineWire.Failure else { return said }
        privateLog("tacitEngine| starfish | unnamed | %@ | %@", f.name, String(f.message.prefix(300)))
        let message = f.message.trimmingCharacters(in: .whitespacesAndNewlines)
        return message.isEmpty ? String(localized: "Starfish could not be read") : String(message.prefix(160))
    }

    /// Tacit's wallet refusing its fee, in either of its wordings: over 5%
    /// of the amount, or over what the review allowed.
    nonisolated static func feeRefused(_ message: String) -> Bool {
        message.contains("more than 5% of this amount") || message.contains("this allows. Try again")
    }

    /// The least amount Tacit's refusal names ("Use at least 14 TAC"), when
    /// it names one: said with the refusal, so the next try goes through.
    nonisolated static func feeLeast(_ message: String) -> String? {
        guard message.contains("more than 5% of this amount"),
              let r = message.range(of: "Use at least [0-9.,]+ [A-Za-z]+", options: .regularExpression) else { return nil }
        return String(message[r].dropFirst("Use at least ".count))
    }

    /// A take-out's or send's, in its own words.
    static func takeOutWords(_ error: Error) -> String {
        if let f = error as? TacitEngineWire.Failure {
            if f.name == "Tor" { return String(localized: "Tor could not connect") }
            if f.name == "Silent" { return String(localized: "Starfish didn't answer") }
            if f.name == "Held" { return String(localized: "Starfish hasn't said if your last send went. Try again in a few minutes") }
            // Tacit's wallet refuses a fee over 5% of the amount (TAC has no
            // floor under that, so about 14 TAC is the least it takes).
            if let least = feeLeast(f.message) { return String(localized: "The fee is too big for that amount. Use at least \(least)") }
            if feeRefused(f.message) { return String(localized: "The fee is too big for that amount. Try a larger one") }
            if f.message.contains("still landing") { return String(localized: "Wait for your last Starfish move to land") }
            if f.message.contains("name could not") || f.name == "BadAddress" { return String(localized: "That name or address could not be checked") }
        }
        return unnamedWords(error)
    }

    // MARK: - TAC from Tacit's first chain (2026-12-17; Tacit opened it)

    /// Moving TAC: the box being prepared, then the one being finished.
    enum Moving: Equatable {
        case idle
        case signing
        case reading
        /// The box a Tacit take-out pays, named "Starfish" on Tacit's page.
        /// `least`: under it the box could not pay to be finished.
        case box(address: String, least: Double)
        /// A box holding too little to be finished, and what it lacks.
        case short(address: String, needs: Double)
        /// A box holding TAC: what reaches Starfish, the relay's tip and
        /// Starfish's fee, all TAC.
        case finish(moves: Double, tip: Double, fee: Double)
        case finishing
        case done(Double)
        case failed(String)
    }

    private(set) var moving: Moving = .idle
    /// Every box holding TAC, finished with one hold (2026-12-17).
    @ObservationIgnored private var finishBoxes: [(n: Int, tip: String, fee: String?, moves: Double)] = []

    var moveBusy: Bool {
        switch moving {
        case .signing, .reading, .finishing: true
        default: false
        }
    }

    /// A box waiting to be finished, if any.
    var readyBox: Move? { moves.first { $0.kind == .tacIn && $0.ready != nil } }

    /// The box to send TAC to, from these Starfish keys; a box already
    /// holding TAC is offered to finish instead.
    func prepareMove(coSigner: String) async {
        guard !DemoMode.isActive, !moveBusy else { return }
        guard !StarfishSwap.shared.busy else { moving = .failed(StarfishSwap.waitWords); return }
        do {
            moving = .signing
            let root = try await key(coSigner) {}
            moving = .reading
            let state = try await TacitEngine.shared.starfishMoveState(root: root)
            for b in state.waiting {
                let tac = b.held.flatMap(TacitEngineWire.eth).map { NSDecimalNumber(decimal: $0).doubleValue }
                add(Move(id: "box:\(b.n)", kind: .tacIn, symbol: "TAC", amount: tac ?? 0, at: .now, box: b.address, n: b.n, ready: tac))
            }
            if state.waiting.first != nil {
                await quoteFinish(coSigner: coSigner)
                return
            }
            // Read before any TAC goes: too little would wait in the box.
            guard let tip = state.tip.flatMap(TacitEngineWire.eth) else {
                moving = .failed(String(localized: "Tacit's relay isn't taking moves right now"))
                stopEngineIfIdle()
                return
            }
            await readTerms()
            let least = Self.leastToFinish(tip: NSDecimalNumber(decimal: tip).doubleValue, fee: terms?.fee["TAC"] ?? 0)
            // Kept before any TAC goes, so the box is never forgotten: one
            // that stays empty for two days goes.
            add(Move(id: "box:\(state.next.n)", kind: .tacIn, symbol: "TAC", amount: 0, at: .now, box: state.next.address, n: state.next.n))
            moving = .box(address: state.next.address, least: least)
        } catch is CancellationError {
            moving = .idle
        } catch {
            moving = .failed(Self.depositWords(error))
        }
        stopEngineIfIdle()
    }

    /// The least TAC worth sending to a box: the relay's tip twice over, as gas
    /// may rise before the finish and the relay may take half again its quote,
    /// and Starfish's fee with the quarter it may rise. Rounded up to 0.01.
    static func leastToFinish(tip: Double, fee: Double) -> Double {
        ((tip * 2 + fee * 1.25) * 100).rounded(.up) / 100
    }

    /// Adding to a box that holds too little.
    func addToBox() {
        if case .short(let address, let needs) = moving { moving = .box(address: address, least: needs) }
    }

    /// What finishing the ready box moves, after Tacit's relay takes its tip
    /// and Starfish its fee. Nothing is proved.
    func quoteFinish(coSigner: String) async {
        guard !DemoMode.isActive, !moveBusy || moving == .reading else { return }
        do {
            moving = .signing
            let root = try await key(coSigner) {}
            moving = .reading
            await readTerms()
            let state = try await TacitEngine.shared.starfishMoveState(root: root)
            let boxes = state.waiting.compactMap { b in b.held.flatMap(TacitEngineWire.eth).map { (b, NSDecimalNumber(decimal: $0).doubleValue) } }
            guard !boxes.isEmpty else {
                moving = .failed(String(localized: "No TAC has reached the box yet"))
                return
            }
            guard let tipHex = state.tip, let tip = TacitEngineWire.eth(tipHex) else {
                moving = .failed(String(localized: "Tacit's relay isn't taking moves right now"))
                return
            }
            let fee = terms?.fee["TAC"] ?? 0
            // The relay may take up to half again its quote by the hold
            // (`starfishMoveComplete`), and each box pays its own tip and
            // fee: the page shows those ceilings, and what lands at least.
            let tipMost = NSDecimalNumber(decimal: tip).doubleValue * 1.5
            // A box too small to pay its own way waits for more TAC.
            let worth = boxes.filter { $0.1 - tipMost - fee > 0 }
            let moves = worth.reduce(0) { $0 + $1.1 - tipMost - fee }
            guard !worth.isEmpty, moves > 0 else {
                // The fullest box is the one to add to; what it holds counts.
                let (box, held) = boxes.max { $0.1 < $1.1 } ?? boxes[0]
                let least = Self.leastToFinish(tip: NSDecimalNumber(decimal: tip).doubleValue, fee: fee)
                moving = .short(address: box.address, needs: max(0.01, ((least - held) * 100).rounded(.up) / 100))
                return
            }
            if let room = TacitEngineWire.tac(state.room).map({ NSDecimalNumber(decimal: $0).doubleValue }), moves > room {
                moving = .failed(String(localized: "Starfish has room for \(Self.amountText(room, "TAC")) right now. Your TAC waits in its box"))
                return
            }
            // The fee may rise a quarter while it proves; past that it stops.
            let feeUnits = UInt64((fee * 1e8 * 1.25).rounded(.up))
            finishBoxes = worth.map { (b, held) in (b.n, tipHex, fee > 0 ? "0x" + String(feeUnits, radix: 16) : nil, held - tipMost - fee) }
            moving = .finish(moves: moves, tip: tipMost * Double(worth.count), fee: fee * Double(worth.count))
        } catch is CancellationError {
            moving = .idle
        } catch {
            moving = .failed(Self.depositWords(error))
        }
    }

    /// Hold to finish: proved here, handed to Tacit's relay, which sends it
    /// to Ethereum and is paid from the box. Your account sends nothing.
    func finishMove(coSigner: String) async {
        guard case .finish(let amount, _, _) = moving, !finishBoxes.isEmpty else { return }
        var moved = 0.0
        do {
            // The key may have gone with the app's last trip to the
            // background: asked again, never a hold that does nothing.
            let root = try await key(coSigner) { moving = .signing }
            moving = .finishing
            // One box after another: each its own proof and relay send.
            for box in finishBoxes {
                _ = try await TacitEngine.shared.starfishMoveComplete(root: root, n: box.n, maxTip: box.tip, maxFee: box.fee)
                moved += box.moves
                moves.removeAll { $0.id == "box:\(box.n)" }
                keepMoves()
                add(Move(id: "local:" + UUID().uuidString, kind: .add, symbol: "TAC", amount: box.moves, at: .now, landed: false))
                landRow(id: "box-\(box.n)", title: String(localized: "Moved \(Self.amountText(box.moves, "TAC")) into Starfish"))
            }
            moving = .done(amount)
            await Notifications.outcome(.moveArrived, id: "starfish:moved:\(Int(Date().timeIntervalSince1970))", place: "Starfish",
                                        body: String(localized: "\(Self.amountText(amount, "TAC")) moved into Starfish"), mark: TacitAccount.name)
        } catch is CancellationError {
            moving = moved > 0 ? .done(moved) : .idle
        } catch {
            // Boxes already finished stay finished; the rest wait.
            moving = moved > 0 ? .done(moved) : .failed(Self.depositWords(error))
        }
        finishBoxes = []
        stopEngineIfIdle()
    }

    func endMove() {
        // A box Tacit's take-out just paid is asked after from here on.
        resume()
        if moveBusy { return }
        moving = .idle
        finishBoxes = []
        stopEngineIfIdle()
    }

    func forget() {
        StarfishReceive.shared.forget()
        TacitTide.shared.forget()
        moves = []
        keepMoves()
        kept = nil
        phase = .idle
        dropKey()
        TacitEngineLogs.forgetScans()
        UserDefaults.standard.removeObject(forKey: Self.key)
    }

    private func keep(_ new: Reading) {
        kept = new
        if let data = try? JSONEncoder().encode(new) { DefaultsWrite.set(data, forKey: Self.key) }
        Earned.shared.note()
    }

    #if DEBUG
    /// `-tacitSample starfish`: sample coins beside the TAC-only sample.
    func sample(coSigner: String) {
        shows = true
        TacitTide.shared.sample(coSigner: coSigner)
        kept = Reading(coSigner: coSigner, held: [Coin(symbol: "ETH", amount: 0.05, earned: 0.0003), Coin(symbol: "TAC", amount: 12.5),
                                                 Coin(symbol: "DAI", amount: 40, earned: 0.12)], asOf: .now,
                       // No one's address: it puts Starfish's line on Receive's card.
                       address: "tacit2:" + String(repeating: "ab", count: 32))
        // `-starfishSent "in:0.05,out:ETH:0.02,refused:0.01,box:120"`: the
        // rows a move draws, nothing sent.
        var list: [Move] = []
        for part in (UserDefaults.standard.string(forKey: "starfishSent") ?? "").split(separator: ",") {
            let f = part.split(separator: ":").map(String.init)
            if f.first == "in", f.count == 2, let v = Double(f[1]) { list.append(Move(id: "s-in", kind: .add, symbol: "ETH", amount: v, at: .now)) }
            if f.first == "out", f.count == 3, let v = Double(f[2]) { list.append(Move(id: "s-out", kind: .takeOut, symbol: f[1], amount: v, at: .now)) }
            if f.first == "link", f.count == 3, let v = Double(f[2]) { gifts = [Gift(n: 7, symbol: f[1], amount: v, at: .now.addingTimeInterval(-7200), coSigner: coSigner, seen: true)] }
            if f.first == "stuck", f.count == 3, let v = Double(f[2]) { list.append(Move(id: "s-stuck", kind: .takeOut, symbol: f[1], amount: v, at: .now.addingTimeInterval(-3 * 3600))) }
            if f.first == "refused", f.count == 2, let v = Double(f[1]) {
                list.append(Move(id: "s-ref", kind: .add, symbol: "ETH", amount: v, at: .now.addingTimeInterval(-8 * 86_400),
                                 reclaim: .init(asset: "", shares: "", amount: "", body: "", refund: ""), refused: true))
            }
            if f.first == "swap", f.count == 4, let v = Double(f[3]) {
                list.append(Move(id: "s-swap", kind: .swap, symbol: f[1], amount: v, at: .now,
                                 swap: .init(buys: f[2], n: 0, toBox: "", fromBox: "", deadline: .now.addingTimeInterval(7200), record: "")))
            }
            if f.first == "box", f.count == 2, let v = Double(f[1]) { list.append(Move(id: "box:0", kind: .tacIn, symbol: "TAC", amount: v, at: .now, n: 0, ready: v)) }
        }
        moves = list
    }

    /// `-starfishAmount`: a page drawn quoted on the demo, at the measured
    /// fees (0.01 ETH in quoted 0.0002 ETH; out, 0.00016 on top).
    func sampleQuote(takeOut symbol: String?, amount: Double, adding: String = "ETH", out: OutToken? = nil) {
        if let symbol {
            let fee = symbol == "ETH" ? 0.00016 : symbol == "TAC" ? 0.4 : 0.6
            takeOut = .quoted(arrives: amount * 0.999, fee: fee, pays: nil)
            // As another token: at the demo's prices, the relay's cut off.
            takeOutAs = out.flatMap { t in
                guard let a = Self.price(symbol), let b = Self.outPrice(t.symbol) ?? (t.symbol == "WBTC" ? 96_000 : nil) else { return nil }
                let runs = symbol == "ETH" ? 0.0003 : 0.9 / a
                let gets = (amount - runs) * a / b * 0.998
                return OutQuote(symbol: t.symbol, gets: gets, atLeast: gets * 0.97, runs: runs, under: 0.002)
            }
        } else if adding == "ETH" {
            deposit = .quoted(arrives: amount - 0.0002, fee: 0.0002, pays: nil)
        } else {
            let usd = (Self.price(adding) ?? 1) * amount * 1.01
            deposit = .quoted(arrives: amount, fee: terms?.fee[adding] ?? 0, pays: usd / (TacitAccount.shared.ethPrice ?? 3000))
        }
    }

    /// `-starfishOpen add:USDC -starfishAmount 500`: quoted at the pool's
    /// price measured 2026-12-21, nothing sent.
    func sampleStable(_ pay: StarfishStables.Pay, amount: Double) async {
        guard let raw = StarfishStables.raw(amount, pay) else { return }
        // Each pool a hair under par: 0.9998.
        stablePlan = try? await StarfishStables.plan(pay, raw: raw) { to, data in
            let dx = UInt128(data.suffix(64), radix: 16) ?? 0, out = dx * 9_998 / 10_000
            let up: UInt128 = to == StarfishStables.threePool ? 1_000_000_000_000 : 1
            let word = String(out * up, radix: 16)
            return "0x" + String(repeating: "0", count: 64 - word.count) + word
        }
        guard let plan = stablePlan else { return }
        let fee = terms?.fee[pay.enters] ?? 0.94
        deposit = .quoted(arrives: Double(plan.units) / 1e8 - fee, fee: fee, pays: nil)
    }

    /// `-starfishOpen force`: the page quoted at the escrow measured
    /// 2026-12-21, nothing sent.
    func sampleForce() { forcing = .quoted(escrow: 0.0013001, network: 0.00045) }

    /// `-starfishCombineSample YES|quoted`: Take out stopped at two amounts,
    /// Combine offered or quoted.
    func sampleCombine(_ symbol: String, quoted: Bool) {
        canCombine = true
        takeOutFits = 0.02
        takeOut = .failed(String(localized: "Up to \(Self.amountText(0.02, symbol)) goes at once. Take the rest after it lands"))
        combineSymbol = symbol
        combineQuote = quoted ? (0.0199, 0.00016) : nil
        if quoted { combining = .quoted(arrives: 0.0199, fee: 0.00016, pays: nil) }
    }

    /// `-starfishMoveSample finish|short|box`: the finish page, the box that
    /// holds too little, or the send to it. Nothing sent.
    func sampleMove(_ how: String) {
        if how == "finish" { moving = .finish(moves: 118.6, tip: 1.2, fee: 0.2) }
        else if how == "short" { moving = .short(address: "0x0000000000000000000000000000000000005f15", needs: 0.12) }
        else { moving = .box(address: "0x0000000000000000000000000000000000005f15", least: 0.25) }
    }
    #endif
}
