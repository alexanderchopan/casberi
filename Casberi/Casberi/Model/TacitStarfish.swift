import Foundation
import Observation

/// STARFISH, TACIT'S SECOND CHAIN, READ (2026-12-16; user: "we will start with
/// reading then add more and more features").
///
/// The account your co-signer already opens at tacit.finance/starfish, read
/// and never moved: ETH, TAC, DAI and wstETH. It has a key of its own, made
/// from a second message, so it is asked for only when you tap Read Starfish,
/// never as part of opening Tacit.
///
/// The root is used for one reading and dropped with the page when Tacit
/// itself is not open. What stays is the last reading, with its date.
@MainActor
@Observable
final class TacitStarfish {

    static let shared = TacitStarfish()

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
        var id: String { symbol }
    }

    /// Public facts only: no root, no note.
    struct Reading: Codable, Equatable {
        let coSigner: String
        let held: [Coin]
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
    }

    /// The last reading, while it belongs to the Tacit account shown.
    var reading: Reading? {
        guard shows || !DemoMode.isActive, let kept, TacitAccount.shared.isMine,
              TacitAccount.shared.reading?.coSigner.lowercased() == kept.coSigner else { return nil }
        return kept
    }

    var held: [Coin] { reading?.held ?? [] }

    /// Recent enough for the totals: three days, as Tacit's own reading.
    var isCurrent: Bool {
        reading.map { Date.now.timeIntervalSince($0.asOf) < TacitAccount.countsFor } ?? false
    }

    /// One coin in dollars; nil with no price or once the reading is old.
    func usd(_ coin: Coin) -> Double? {
        guard isCurrent else { return nil }
        let tacit = TacitAccount.shared
        return switch coin.symbol {
        case "ETH": tacit.ethPrice.map { coin.amount * $0 }
        case "TAC": tacit.tacPrice.map { coin.amount * $0 }
        default: tacit.usd(coin: coin.symbol, coin.amount)
        }
    }

    /// What the Private total adds; nil with nothing current and priced.
    var countedUSD: Double? {
        let priced = held.compactMap(usd)
        return priced.isEmpty ? nil : priced.reduce(0, +)
    }

    /// "Starfish", with its day once the reading no longer counts.
    var fact: String {
        guard let reading, !isCurrent else { return "Starfish" }
        return String(localized: "Starfish · read \(reading.asOf.formatted(.dateTime.month(.abbreviated).day()))")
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

    /// The read row stands: never read, old, stopped, under way, or a move
    /// that a read would show landed.
    var needsReading: Bool {
        if case .failed = phase { return true }
        return reading == nil || !isCurrent || isBusy || sent != nil || leaving != nil
    }

    var isBusy: Bool {
        switch phase {
        case .connecting, .signing, .reading: true
        case .idle, .failed: false
        }
    }

    /// Asks `coSigner` to open the account, reads it once and keeps what it
    /// holds. A cancelled ask leaves the page as it was.
    func read(coSigner: String) async {
        guard !DemoMode.isActive, !isBusy, !TacitAccount.shared.isBusy else { return }
        // Tor first, so a signature is never spent on a read that cannot
        // leave (`TacitAccount.open`).
        phase = .connecting
        guard await Self.torReady() else {
            phase = .failed(String(localized: "Tor could not connect"))
            return
        }
        phase = .signing
        do {
            var root = try await TacitPocket.signInStarfish(coSigner: coSigner)
            defer { for i in root.indices { root[i] = 0 } }
            phase = .reading
            let read = try await TacitEngine.shared.starfishRead(root: root)
            let me = coSigner.lowercased()
            let held = read.held.compactMap { coin -> Coin? in
                guard let amount = TacitEngineWire.tac(coin.units) else { return nil }
                return Coin(symbol: coin.symbol, amount: NSDecimalNumber(decimal: amount).doubleValue)
            }
            // A coin that could not be read is an outage, never a zero.
            guard held.count == read.held.count, !held.isEmpty else {
                throw TacitEngineWire.Failure(name: "BadReply", message: "an amount could not be read")
            }
            let address = try? await TacitEngine.shared.starfishAddress(root: root)
            keep(Reading(coSigner: me, held: held.filter { $0.amount > 0 }, asOf: .now, address: address?.address ?? kept?.address))
            // A read after the deposit's few minutes shows it, or says why not.
            if let s = sent, Date.now.timeIntervalSince(s.at) > 4 * 60 { sent = nil }
            if let l = leaving, Date.now.timeIntervalSince(l.at) > 4 * 60 { leaving = nil }
            NSLog("tacitEngine| starfish | read in %d ms", read.ms)
            phase = .idle
            await TacitAccount.shared.readPriceIfStale()
        } catch is CancellationError {
            phase = .idle
        } catch {
            if let f = error as? TacitEngineWire.Failure { NSLog("tacitEngine| starfish | FAILED %@: %@", f.name, f.message) }
            let words = TacitAccount.words(error)
            phase = .failed(words == String(localized: "Tacit could not be read") ? String(localized: "Starfish could not be read") : words)
        }
        // With Tacit itself closed, the page and the root in it go.
        if !TacitAccount.shared.isOpen, !TacitAccount.shared.isBusy { TacitEngine.shared.stop() }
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

    // MARK: - Add ETH (2026-12-16; user: "Add Deposit too")

    /// Starfish's landing contract (beta), the one place a deposit may go.
    static let landing = "0x000000000000001a8f86d612db457d7c0252a282"

    enum Deposit: Equatable {
        case idle
        case signing
        case quoting
        /// What arrives and Tacit's fee, in ETH.
        case quoted(arrives: Double, fee: Double)
        case proving
        case sending
        case sent
        case failed(String)
    }

    private(set) var deposit: Deposit = .idle
    /// The ETH last sent, until a read shows it landed: Tacit's list says it
    /// is on its way.
    private(set) var sent: (eth: Double, at: Date)?
    /// The root, in memory only while the page is up: zeroed by
    /// `endDeposit`, never written anywhere.
    @ObservationIgnored private var depositRoot: [UInt8] = []
    @ObservationIgnored private var depositUnits: UInt64 = 0

    var depositBusy: Bool {
        switch deposit {
        case .signing, .quoting, .proving, .sending: true
        default: false
        }
    }

    /// Your co-signer opens the account (once per page), then Tacit's wallet
    /// reads it and states its fee. Nothing is proved or sent.
    func quoteDeposit(eth: Double, coSigner: String) async {
        guard !DemoMode.isActive, !depositBusy, let owner = YourAccountKey.address,
              eth > 0, let units = UInt64(exactly: (eth * 1e8).rounded(.down)), units > 0 else { return }
        await TacitEngine.shared.starfishDepositCancel()
        do {
            if depositRoot.isEmpty {
                deposit = .signing
                guard await Self.torReady() else { throw TacitEngineWire.Failure(name: "Tor", message: "Tor could not connect") }
                depositRoot = try await TacitPocket.signInStarfish(coSigner: coSigner)
            }
            deposit = .quoting
            let q = try await TacitEngine.shared.starfishDepositStart(root: depositRoot, owner: owner, units: units)
            guard let amount = TacitEngineWire.tac(q.amount), let fee = TacitEngineWire.tac(q.fee),
                  amount * pow(Decimal(10), 8) == Decimal(units) else {
                throw TacitEngineWire.Failure(name: "BadReply", message: "the quote could not be read")
            }
            depositUnits = units
            let feeETH = NSDecimalNumber(decimal: fee).doubleValue
            deposit = .quoted(arrives: max(0, Double(units) / 1e8 - feeETH), fee: feeETH)
        } catch is CancellationError {
            deposit = .idle
        } catch {
            deposit = .failed(Self.depositWords(error))
        }
    }

    /// Hold to send: Tacit's wallet proves the deposit and hands it to
    /// Starfish's leader, then your account sends its one transaction, run
    /// against Ethereum first and signed with Face ID. The transaction is
    /// held to Starfish's landing contract and exactly the amount quoted.
    func sendDeposit() async {
        guard case .quoted = deposit, depositUnits > 0 else { return }
        let units = depositUnits
        deposit = .proving
        var handed = false
        do {
            let tx = try await TacitEngine.shared.starfishDepositGo()
            handed = true
            let wei = Decimal(units) * pow(Decimal(10), 10)
            guard tx.to.lowercased() == Self.landing, TacitEngineWire.eth(tx.value).map({ $0 * pow(Decimal(10), 18) }) == wei,
                  tx.data.hasPrefix("0x"), tx.data.count > 10 else {
                throw TacitEngineWire.Failure(name: "Unchecked", message: "the deposit is not the one quoted")
            }
            deposit = .sending
            let result = try await YourAccountChain.privateCalls(
                [(to: tx.to, data: tx.data, value: NSDecimalNumber(decimal: wei).stringValue)],
                on: YourAccountOp.ethereum, reason: String(localized: "Add to Starfish"), stage: { _ in })
            switch result.outcome {
            case .dryRun:
                throw TacitEngineWire.Failure(name: "Unchecked", message: "nothing was sent")
            case .landed(let transaction, _):
                await TacitEngine.shared.starfishDepositSent(hash: transaction ?? "sent", error: nil)
            case .pending:
                await TacitEngine.shared.starfishDepositSent(hash: "sent", error: nil)
            }
            sent = (Double(units) / 1e8, .now)
            zeroRoot()
            deposit = .sent
        } catch {
            if handed { await TacitEngine.shared.starfishDepositSent(hash: nil, error: String(describing: error)) }
            else { await TacitEngine.shared.starfishDepositCancel() }
            deposit = error is CancellationError ? .idle : .failed(Self.depositWords(error))
        }
    }

    /// A new amount: the quote goes, the opened account stays (no second
    /// signature for the same page).
    func dropQuotes() {
        if depositBusy || takeOutBusy { return }
        if case .quoted = deposit { deposit = .idle }
        if case .failed = deposit { deposit = .idle }
        if case .quoted = takeOut { takeOut = .idle }
        if case .failed = takeOut { takeOut = .idle }
        Task { await TacitEngine.shared.starfishDepositCancel() }
    }

    /// The page put away: the root goes, and a quote not sent is dropped.
    func endDeposit() {
        zeroRoot()
        if depositBusy { return }
        deposit = .idle
        Task { await TacitEngine.shared.starfishDepositCancel() }
    }

    private func zeroRoot() {
        for i in depositRoot.indices { depositRoot[i] = 0 }
        depositRoot = []
        depositUnits = 0
    }

    // MARK: - Take out (2026-12-16; user: "so we have a full loop")

    /// Starfish's asset numbers, as Tacit's wallet counts them.
    static let assets: [String: Int] = ["ETH": 1, "TAC": 2, "DAI": 3, "wstETH": 4]

    /// The token being taken out, and what that page stands at.
    private(set) var takeOut: Deposit = .idle
    private(set) var leaving: (amount: Double, symbol: String, at: Date)?
    @ObservationIgnored private var takeRoot: [UInt8] = []
    /// After a quote over what you hold with the fee: the most that fits.
    private(set) var takeOutFits: Double?

    var takeOutBusy: Bool {
        switch takeOut {
        case .signing, .quoting, .proving, .sending: true
        default: false
        }
    }

    /// Your co-signer opens the account (once per page), then Tacit's wallet
    /// states the fee and what reaches your account. Nothing is proved.
    func quoteTakeOut(symbol: String, amount: Double, coSigner: String) async {
        guard !DemoMode.isActive, !takeOutBusy, let to = YourAccountKey.address, let asset = Self.assets[symbol],
              amount > 0, let units = UInt64(exactly: (amount * 1e8).rounded(.down)), units > 0 else { return }
        await TacitEngine.shared.starfishDepositCancel()
        do {
            if takeRoot.isEmpty {
                takeOut = .signing
                guard await Self.torReady() else { throw TacitEngineWire.Failure(name: "Tor", message: "Tor could not connect") }
                takeRoot = try await TacitPocket.signInStarfish(coSigner: coSigner)
            }
            takeOut = .quoting
            let q = try await TacitEngine.shared.starfishExitStart(root: takeRoot, asset: asset, units: units, to: to)
            guard let fee = TacitEngineWire.tac(q.fee), let arrives = TacitEngineWire.tac(q.arrives) else {
                throw TacitEngineWire.Failure(name: "BadReply", message: "the quote could not be read")
            }
            let feeAmount = NSDecimalNumber(decimal: fee).doubleValue
            // Tacit's fee leaves on top of the amount (measured 2026-12-16:
            // 0.01 ETH out quoted 0.00999 arriving and 0.00016 ETH fee).
            let held = reading?.held.first { $0.symbol == symbol }?.amount ?? 0
            takeOutFits = nil
            guard Double(units) / 1e8 + feeAmount <= held + 1e-9 else {
                let fits = (held - feeAmount * 1.05) * 1e8
                takeOutFits = fits > 0 ? fits.rounded(.down) / 1e8 : nil
                takeOut = .failed(String(localized: "Leave room for the \(Self.amountText(feeAmount, symbol)) fee"))
                return
            }
            takeOut = .quoted(arrives: NSDecimalNumber(decimal: arrives).doubleValue, fee: feeAmount)
        } catch is CancellationError {
            takeOut = .idle
        } catch {
            takeOut = .failed(Self.depositWords(error))
        }
    }

    /// Hold to take out: proved here and handed to Starfish's leader; the
    /// block that takes it pays your account. Nothing to sign with Face ID.
    func sendTakeOut(symbol: String) async {
        guard case .quoted(let arrives, _) = takeOut else { return }
        takeOut = .proving
        do {
            _ = try await TacitEngine.shared.starfishExitGo()
            leaving = (arrives, symbol, .now)
            zeroTakeRoot()
            takeOut = .sent
        } catch {
            await TacitEngine.shared.starfishDepositCancel()
            takeOut = error is CancellationError ? .idle : .failed(Self.depositWords(error))
        }
    }

    static func amountText(_ v: Double, _ symbol: String) -> String {
        "\(v.formatted(.number.precision(.significantDigits(1...4)))) \(symbol)"
    }

    func endTakeOut() {
        zeroTakeRoot()
        if takeOutBusy { return }
        takeOut = .idle
        Task { await TacitEngine.shared.starfishDepositCancel() }
    }

    private func zeroTakeRoot() {
        for i in takeRoot.indices { takeRoot[i] = 0 }
        takeRoot = []
    }

    /// A deposit's failure in plain words, as Tacit's own.
    static func depositWords(_ error: Error) -> String {
        if let f = error as? TacitEngineWire.Failure {
            switch f.name {
            case "Tor": return String(localized: "Tor could not connect")
            case "Unchecked": return String(localized: "This deposit could not be checked, so nothing was sent")
            default: break
            }
            if f.message.contains("cap") { return String(localized: "Starfish is full for ETH right now") }
            if f.message.contains("node fee") { return String(localized: "Add more than the fee") }
        }
        return TacitAccount.words(error)
    }

    func forget() {
        sent = nil
        leaving = nil
        kept = nil
        phase = .idle
        UserDefaults.standard.removeObject(forKey: Self.key)
    }

    private func keep(_ new: Reading) {
        kept = new
        if let data = try? JSONEncoder().encode(new) { UserDefaults.standard.set(data, forKey: Self.key) }
    }

    #if DEBUG
    /// `-tacitSample starfish`: sample coins beside the TAC-only sample.
    func sample(coSigner: String) {
        shows = true
        kept = Reading(coSigner: coSigner, held: [Coin(symbol: "ETH", amount: 0.05), Coin(symbol: "TAC", amount: 12.5),
                                                 Coin(symbol: "DAI", amount: 40)], asOf: .now)
        // `-starfishSent "in:0.05,out:ETH:0.02"`: the On its way rows.
        for part in (UserDefaults.standard.string(forKey: "starfishSent") ?? "").split(separator: ",") {
            let f = part.split(separator: ":").map(String.init)
            if f.first == "in", f.count == 2, let v = Double(f[1]) { sent = (v, .now) }
            if f.first == "out", f.count == 3, let v = Double(f[2]) { leaving = (v, f[1], .now) }
        }
    }

    /// `-starfishAmount`: a page drawn quoted on the demo, at the measured
    /// fees (0.01 ETH in quoted 0.0002 ETH; out, 0.00016 on top).
    func sampleQuote(takeOut symbol: String?, amount: Double) {
        if let symbol {
            let fee = symbol == "ETH" ? 0.00016 : symbol == "TAC" ? 0.4 : 0.6
            takeOut = .quoted(arrives: amount * 0.999, fee: fee)
        } else {
            deposit = .quoted(arrives: amount - 0.0002, fee: 0.0002)
        }
    }
    #endif
}
