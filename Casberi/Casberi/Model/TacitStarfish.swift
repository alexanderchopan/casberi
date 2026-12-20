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
            moves = list.filter { Date.now.timeIntervalSince($0.at) < ($0.refused ? 14 : 2) * 86_400 }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { TacitStarfish.shared.dropKey() }
        }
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
        case .signing: return ("Starfish", String(localized: "Waiting on your co-signer"), false)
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
    private func key(_ coSigner: String, signing: () -> Void) async throws -> [UInt8] {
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
            for m in moves where m.kind != .tacIn && !m.refused {
                if m.id.hasPrefix("local:") {
                    if Date.now.timeIntervalSince(m.at) > 4 * 60 { moves.removeAll { $0.id == m.id } }
                } else if let s = try? await TacitEngine.shared.starfishStatus(id: m.id), s.ok, s.status == "landed" {
                    moves.removeAll { $0.id == m.id }
                }
            }
            keepMoves()
            NSLog("tacitEngine| starfish | read in %d ms", read.ms)
            phase = .idle
            await TacitAccount.shared.readPriceIfStale()
        } catch is CancellationError {
            phase = .idle
        } catch {
            if let f = error as? TacitEngineWire.Failure { NSLog("tacitEngine| starfish | FAILED %@: %@", f.name, f.message) }
            let words = Self.depositWords(error)
            phase = .failed(words == String(localized: "Tacit could not be read") ? String(localized: "Starfish could not be read") : words)
        }
        stopEngineIfIdle()
    }

    /// With Tacit itself closed and nothing under way, the page goes. The
    /// key stays here, in memory, for the sitting.
    private func stopEngineIfIdle() {
        if !TacitAccount.shared.isOpen, !TacitAccount.shared.isBusy, !depositBusy, !takeOutBusy, !moveBusy {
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
                              fee: ["ETH": 0.0002, "TAC": 4, "DAI": 6, "wstETH": 0.0002], seconds: 300, at: .now)
            }
            #endif
            return
        }
        if let t = terms, Date.now.timeIntervalSince(t.at) < 60 { return }
        guard let t = try? await TacitEngine.shared.starfishTerms() else { return }
        var room: [String: Double] = [:], fee: [String: Double] = [:], price: [String: Double] = [:]
        for a in t.assets {
            guard let symbol = Self.symbol(a.asset) else { continue }
            room[symbol] = TacitEngineWire.tac(a.room).map { NSDecimalNumber(decimal: $0).doubleValue }
            fee[symbol] = TacitEngineWire.tac(a.fee).map { NSDecimalNumber(decimal: $0).doubleValue }
            price[symbol] = a.price.flatMap(TacitEngineWire.eth).map { NSDecimalNumber(decimal: $0).doubleValue }
        }
        terms = Terms(room: room, fee: fee, seconds: t.seconds, at: .now, price: price)
        mark(price)
        await tellRoom()
        stopEngineIfIdle()
    }

    // MARK: - Its rate, measured (2026-12-17)

    /// **STARFISH PUBLISHES NO RATE, SO IT IS MEASURED:** a share's worth,
    /// kept about twice a day for two months, and the rise between the
    /// oldest and newest mark, a year's worth. None under a day of marks,
    /// as Tacit's own (prd §1999).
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
            await Notifications.outcome(.moveSent, id: "starfish:room:\(symbol):\(Int(Date().timeIntervalSince1970))", place: "Starfish",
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
        }
        /// The spend's id at Starfish's leader; `box:<n>` for a TAC box.
        let id: String
        let kind: Kind
        let symbol: String
        /// What lands (add) or leaves with its fee (take-out, send).
        let amount: Double
        let at: Date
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
    }

    private(set) var moves: [Move] = []
    private static let movesKey = "tacit.starfish.moves.v1"
    @ObservationIgnored private var watching: Set<String> = []

    private func keepMoves() {
        if let data = try? JSONEncoder().encode(moves) { DefaultsWrite.set(data, forKey: Self.movesKey) }
    }

    private func add(_ move: Move) {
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
        for m in moves where !m.landed && !m.refused && (m.kind != .tacIn || shown(m)) { watch(m) }
    }

    /// The words under a move's row.
    func line(_ m: Move) -> String {
        let slow = Date.now.timeIntervalSince(m.at) > max(600, Double(terms?.seconds ?? 300) * 2)
        switch m.kind {
        case .add where m.refused: return String(localized: "Not taken · Get it back")
        case .tacIn where m.ready != nil: return String(localized: "Ready · Finish moving")
        case .tacIn: return String(localized: "Leaving Tacit for Starfish")
        case _ where slow: return String(localized: "Waiting on Starfish's next block")
        case .add: return String(localized: "On its way to Starfish")
        case .takeOut: return String(localized: "On its way back")
        case .send: return String(localized: "Being sent privately")
        }
    }

    /// A TAC box shows once the take-out to it is under way or done.
    func shown(_ m: Move) -> Bool {
        guard m.kind == .tacIn else { return true }
        if m.ready != nil { return true }
        return TacitOut.shared.leaving.contains { $0.to.lowercased() == m.box?.lowercased() }
    }

    private func watch(_ m: Move) {
        guard watching.insert(m.id).inserted else { return }
        Task {
            defer { watching.remove(m.id) }
            let began = Date()
            while Date().timeIntervalSince(began) < 30 * 60 {
                guard let now = moves.first(where: { $0.id == m.id }), !now.landed, !now.refused else { return }
                if now.kind == .tacIn {
                    if let box = now.box, let b = try? await TacitEngine.shared.starfishBox(address: box), b.ready,
                       let tac = TacitEngineWire.eth(b.held) {
                        update(m.id) { $0.ready = NSDecimalNumber(decimal: tac).doubleValue }
                        await Notifications.outcome(.moveSent, id: "starfish:box:" + m.id, place: "Starfish",
                                                    body: String(localized: "Your TAC is ready to finish moving into Starfish"), mark: TacitAccount.name)
                        return
                    }
                } else if !now.id.hasPrefix("local:"), let s = try? await TacitEngine.shared.starfishStatus(id: now.id) {
                    if s.ok, s.status == "landed" { await landed(now); return }
                    if s.status == "refused" { await refused(now); return }
                }
                stopEngineIfIdle()
                try? await Task.sleep(for: .seconds(15))
            }
        }
    }

    private func update(_ id: String, _ change: (inout Move) -> Void) {
        guard let i = moves.firstIndex(where: { $0.id == id }) else { return }
        change(&moves[i])
        keepMoves()
    }

    /// Landed: the balance moves by it, no read needed, and you are told.
    private func landed(_ m: Move) async {
        update(m.id) { $0.landed = true }
        if var r = kept {
            let sign: Double = m.kind == .add ? 1 : -1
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
        moves.removeAll { $0.id == m.id }
        keepMoves()
        let amount = Self.amountText(m.amount, m.symbol)
        let body = switch m.kind {
        case .add: String(localized: "\(amount) is in Starfish")
        case .takeOut: String(localized: "\(amount) left Starfish for your account")
        default: String(localized: "\(amount) sent privately")
        }
        let rowTitle = switch m.kind {
        case .add: String(localized: "Added \(amount) to Starfish")
        case .takeOut: String(localized: "Took \(amount) out of Starfish")
        default: String(localized: "Sent \(amount) privately on Starfish")
        }
        landRow(id: m.id, title: rowTitle)
        await Notifications.outcome(.moveSent, id: "starfish:" + m.id, place: "Starfish", body: body, mark: TacitAccount.name)
    }

    /// **IN TRANSACTIONS (2026-12-17):** a move that landed stays, as
    /// Tacit's own do: a Wallet row under the private-activity prefix,
    /// once per move, kept to retry if the save fails (`PrivateActivity`).
    private func landRow(id: String, title: String) {
        guard !DemoMode.isActive, let context = SharedStore.live?.mainContext else { return }
        let ref = PrivateMoney.activityPrefix + "starfish-" + id
        guard ((try? context.fetchCount(FetchDescriptor<Thing>(predicate: #Predicate { $0.sourceRef == ref }))) ?? 0) == 0 else { return }
        let thing = Thing(kind: .link, title: title, content: "", source: "Wallet", capturedAt: .now, sourceRef: ref)
        context.insert(thing)
        PrivateActivity.keep(PrivateActivity.Unsaved.Row(ref: ref, title: title, content: "", at: thing.capturedAt), in: context)
    }

    /// Refused: a take-out or send never left; an add waits to be got back.
    private func refused(_ m: Move) async {
        let amount = Self.amountText(m.amount, m.symbol)
        if m.kind == .add, m.reclaim != nil {
            update(m.id) { $0.refused = true }
            await Notifications.outcome(.moveSent, id: "starfish:refused:" + m.id, place: "Starfish",
                                        body: String(localized: "Starfish didn't take your \(amount). Get it back from Tacit's list"), mark: TacitAccount.name)
        } else {
            moves.removeAll { $0.id == m.id }
            keepMoves()
            await Notifications.outcome(.moveSent, id: "starfish:refused:" + m.id, place: "Starfish",
                                        body: String(localized: "Starfish didn't take it. Your \(amount) stayed where it was"), mark: TacitAccount.name)
        }
    }

    /// Get back a deposit no block took in: the landing contract's
    /// `reclaim`, sent by your account after Face ID. Run against Ethereum
    /// first, so one asked too soon goes nowhere.
    private(set) var reclaiming: String?
    private(set) var reclaimWords: String?

    func reclaim(_ m: Move) async {
        guard let r = m.reclaim, reclaiming == nil else { return }
        reclaiming = m.id
        reclaimWords = nil
        defer { reclaiming = nil }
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
                ? String(localized: "Not yet: Starfish lets a deposit come back a week after it was sent")
                : Self.depositWords(error)
            NSLog("tacitEngine| starfish | reclaim: %@", String(describing: error))
        }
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
        await TacitEngine.shared.starfishDepositCancel()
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

    /// Hold to send: Tacit's wallet proves the deposit and hands it to
    /// Starfish's leader, then your account sends its one transaction, run
    /// against Ethereum first and signed with Face ID. The transaction is
    /// held to its contract and to what was quoted: exactly the ETH, or at
    /// most the ETH a token may cost.
    func sendDeposit() async {
        guard case .quoted(let arrives, _, _) = deposit, depositUnits > 0 else { return }
        let units = depositUnits, symbol = depositSymbol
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
            if symbol == "ETH" {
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
            let result = try await YourAccountChain.privateCalls(
                [(to: tx.to, data: tx.data, value: NSDecimalNumber(decimal: value).stringValue)],
                on: YourAccountOp.ethereum, reason: String(localized: "Add to Starfish"), stage: { _ in })
            switch result.outcome {
            case .dryRun:
                throw TacitEngineWire.Failure(name: "Unchecked", message: "nothing was sent")
            case .landed(let transaction, _):
                await TacitEngine.shared.starfishDepositSent(hash: transaction ?? "sent", error: nil)
            case .pending:
                await TacitEngine.shared.starfishDepositSent(hash: "sent", error: nil)
            }
            add(Move(id: tx.id ?? "", kind: .add, symbol: symbol, amount: arrives, at: .now, reclaim: tx.reclaim))
            deposit = .sent
        } catch {
            if handed { await TacitEngine.shared.starfishDepositSent(hash: nil, error: String(describing: error)) }
            else { await TacitEngine.shared.starfishDepositCancel() }
            deposit = error is CancellationError ? .idle : .failed(Self.depositWords(error))
        }
    }

    /// A new amount: the quote goes, the opened account stays.
    func dropQuotes() {
        if depositBusy || takeOutBusy { return }
        if case .quoted = deposit { deposit = .idle }
        if case .failed = deposit { deposit = .idle }
        if case .quoted = takeOut { takeOut = .idle }
        if case .failed = takeOut { takeOut = .idle }
        takeOutFits = nil
        Task { await TacitEngine.shared.starfishDepositCancel() }
    }

    /// The page put away: a quote not sent is dropped. The key stays for
    /// the sitting.
    func endDeposit() {
        depositUnits = 0
        if depositBusy { return }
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
    @ObservationIgnored private var takeOutTo: String?
    /// The token being taken out, so a failure behind the sheet reopens it.
    @ObservationIgnored private(set) var takeOutSymbol: String?
    /// Closes the sheet once proving starts; nil where it stays.
    @ObservationIgnored var onAway: (() -> Void)?
    @ObservationIgnored private var takeOutAmount: Double = 0

    var takeOutBusy: Bool {
        switch takeOut {
        case .signing, .quoting, .proving, .sending: true
        default: false
        }
    }

    /// Whether `text` names a Starfish account a private send can pay: a
    /// whole `tacit2:` address or a .wei name.
    nonisolated static func isStarfishAddress(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return t.range(of: "^tacit2:[0-9a-f]{64}$", options: .regularExpression) != nil
            || t.range(of: "^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.wei$", options: .regularExpression) != nil
    }

    /// Your co-signer opens the account (once a sitting), then Tacit's
    /// wallet states the fee and what arrives. Nothing is proved. `to` nil
    /// is your public account; a `tacit2:` address or .wei name is a
    /// private send that never leaves Starfish.
    func quoteTakeOut(symbol: String, amount: Double, to: String? = nil, coSigner: String) async {
        guard !DemoMode.isActive, !takeOutBusy, let mine = YourAccountKey.address, let asset = Self.assets[symbol],
              amount > 0, let units = UInt64(exactly: (amount * 1e8).rounded(.down)), units > 0 else { return }
        let payee = to.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() } ?? mine
        if to != nil, !Self.isStarfishAddress(payee) { takeOut = .failed(String(localized: "That isn't a Starfish address")); return }
        await TacitEngine.shared.starfishDepositCancel()
        do {
            takeOut = .signing
            let root = try await key(coSigner) {}
            takeOut = .quoting
            let q = try await TacitEngine.shared.starfishExitStart(root: root, asset: asset, units: units, to: payee)
            guard let fee = TacitEngineWire.tac(q.fee), let arrives = TacitEngineWire.tac(q.arrives) else {
                throw TacitEngineWire.Failure(name: "BadReply", message: "the quote could not be read")
            }
            let feeAmount = NSDecimalNumber(decimal: fee).doubleValue
            // Tacit's fee leaves on top of the amount (measured 2026-12-16:
            // 0.01 ETH out quoted 0.00999 arriving and 0.00016 ETH fee).
            let held = held(symbol)
            takeOutFits = nil
            guard Double(units) / 1e8 + feeAmount <= held + 1e-9 else {
                await TacitEngine.shared.starfishDepositCancel()
                let fits = (held - feeAmount * 1.05) * 1e8
                takeOutFits = fits > 0 ? fits.rounded(.down) / 1e8 : nil
                takeOut = .failed(String(localized: "Leave room for the \(Self.amountText(feeAmount, symbol)) fee"))
                return
            }
            takeOutTo = to == nil ? nil : payee
            takeOutAmount = Double(units) / 1e8 + feeAmount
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
            takeOut = .failed(String(localized: "Up to \(Self.amountText(most, symbol)) goes at once. Take the rest after it lands"))
        } catch {
            takeOut = .failed(Self.takeOutWords(error))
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
        let steps = PrivateSendSteps.shared
        // Never over another move's run in its own page.
        var away = false
        if steps.run?.isRunning != true {
            steps.forget(.move)
            steps.begin(.move, plan: Self.takeOutPlan, quiet: true)
            away = steps.sendAway(from: .starfishOut,
                                  landed: takeOutTo == nil ? String(localized: "Back in your account")
                                                           : String(localized: "Sent from Starfish"))
            if away { onAway?() }
        }
        do {
            let posted = try await TacitEngine.shared.starfishExitGo()
            add(Move(id: posted.id.isEmpty ? "local:" + UUID().uuidString : posted.id, kind: takeOutTo == nil ? .takeOut : .send,
                     symbol: symbol, amount: takeOutAmount, at: .now, to: takeOutTo.map { AddressTail.short($0) }))
            if away {
                steps.mark(.sent, from: .starfishOut)
                steps.finish(from: .starfishOut)
                // Its sheet is gone: the next one opens fresh.
                takeOut = .idle
                stopEngineIfIdle()
            } else {
                takeOut = .sent
            }
        } catch {
            await TacitEngine.shared.starfishDepositCancel()
            let cancelled = error is CancellationError
            let words = Self.takeOutWords(error)
            if away {
                if !cancelled { steps.fail(words, from: .starfishOut, nothingMoved: true) }
                else { steps.clearAway() }
                takeOut = .idle
                stopEngineIfIdle()
            } else {
                takeOut = cancelled ? .idle : .failed(words)
            }
        }
    }

    /// Proving, then handing it to Starfish's leader.
    @MainActor static var takeOutPlan: PrivateSendSteps.Plan {
        PrivateSendSteps.Plan(steps: [
            .proving,
            PrivateSendSteps.Step(key: .sent, running: String(localized: "Handing to Starfish"),
                                  done: String(localized: "Handed to Starfish")),
        ])
    }

    static func amountText(_ v: Double, _ symbol: String) -> String {
        "\(v.formatted(.number.precision(.significantDigits(1...4)))) \(symbol)"
    }

    func endTakeOut() {
        if takeOutBusy { return }
        takeOut = .idle
        takeOutFits = nil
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
        NSLog("tacitEngine| starfish | unnamed | %@ | %@", f.name, String(f.message.prefix(300)))
        let message = f.message.trimmingCharacters(in: .whitespacesAndNewlines)
        return message.isEmpty ? String(localized: "Starfish could not be read") : String(message.prefix(160))
    }

    /// A take-out's or send's, in its own words.
    static func takeOutWords(_ error: Error) -> String {
        if let f = error as? TacitEngineWire.Failure {
            if f.name == "Tor" { return String(localized: "Tor could not connect") }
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
        case box(address: String)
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
            // Kept before any TAC goes, so the box is never forgotten: one
            // that stays empty for two days goes.
            add(Move(id: "box:\(state.next.n)", kind: .tacIn, symbol: "TAC", amount: 0, at: .now, box: state.next.address, n: state.next.n))
            moving = .box(address: state.next.address)
        } catch is CancellationError {
            moving = .idle
        } catch {
            moving = .failed(Self.depositWords(error))
        }
        stopEngineIfIdle()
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
                moving = .failed(String(localized: "Too little TAC in the box to pay the relay"))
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
            await Notifications.outcome(.moveSent, id: "starfish:moved:\(Int(Date().timeIntervalSince1970))", place: "Starfish",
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
        moves = []
        keepMoves()
        kept = nil
        phase = .idle
        dropKey()
        UserDefaults.standard.removeObject(forKey: Self.key)
    }

    private func keep(_ new: Reading) {
        kept = new
        if let data = try? JSONEncoder().encode(new) { DefaultsWrite.set(data, forKey: Self.key) }
    }

    #if DEBUG
    /// `-tacitSample starfish`: sample coins beside the TAC-only sample.
    func sample(coSigner: String) {
        shows = true
        kept = Reading(coSigner: coSigner, held: [Coin(symbol: "ETH", amount: 0.05, earned: 0.0003), Coin(symbol: "TAC", amount: 12.5),
                                                 Coin(symbol: "DAI", amount: 40, earned: 0.12)], asOf: .now)
        // `-starfishSent "in:0.05,out:ETH:0.02,refused:0.01,box:120"`: the
        // rows a move draws, nothing sent.
        var list: [Move] = []
        for part in (UserDefaults.standard.string(forKey: "starfishSent") ?? "").split(separator: ",") {
            let f = part.split(separator: ":").map(String.init)
            if f.first == "in", f.count == 2, let v = Double(f[1]) { list.append(Move(id: "s-in", kind: .add, symbol: "ETH", amount: v, at: .now)) }
            if f.first == "out", f.count == 3, let v = Double(f[2]) { list.append(Move(id: "s-out", kind: .takeOut, symbol: f[1], amount: v, at: .now)) }
            if f.first == "refused", f.count == 2, let v = Double(f[1]) {
                list.append(Move(id: "s-ref", kind: .add, symbol: "ETH", amount: v, at: .now.addingTimeInterval(-8 * 86_400),
                                 reclaim: .init(asset: "", shares: "", amount: "", body: "", refund: ""), refused: true))
            }
            if f.first == "box", f.count == 2, let v = Double(f[1]) { list.append(Move(id: "box:0", kind: .tacIn, symbol: "TAC", amount: v, at: .now, n: 0, ready: v)) }
        }
        moves = list
    }

    /// `-starfishAmount`: a page drawn quoted on the demo, at the measured
    /// fees (0.01 ETH in quoted 0.0002 ETH; out, 0.00016 on top).
    func sampleQuote(takeOut symbol: String?, amount: Double, adding: String = "ETH") {
        if let symbol {
            let fee = symbol == "ETH" ? 0.00016 : symbol == "TAC" ? 0.4 : 0.6
            takeOut = .quoted(arrives: amount * 0.999, fee: fee, pays: nil)
        } else if adding == "ETH" {
            deposit = .quoted(arrives: amount - 0.0002, fee: 0.0002, pays: nil)
        } else {
            let usd = (Self.price(adding) ?? 1) * amount * 1.01
            deposit = .quoted(arrives: amount, fee: terms?.fee[adding] ?? 0, pays: usd / (TacitAccount.shared.ethPrice ?? 3000))
        }
    }

    /// `-starfishMoveSample finish`: the finish page, nothing sent.
    func sampleMove(_ how: String) {
        if how == "finish" { moving = .finish(moves: 118.6, tip: 1.2, fee: 0.2) }
        else { moving = .box(address: "0x0000000000000000000000000000000000005f15") }
    }
    #endif
}
