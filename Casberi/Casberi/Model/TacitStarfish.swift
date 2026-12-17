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
        if TorRoute.available, !TorClient.shared.isConnected {
            phase = .connecting
            let began = Date()
            TorClient.shared.start()
            while !TorClient.shared.isConnected, Date().timeIntervalSince(began) < 90 {
                try? await Task.sleep(for: .milliseconds(500))
            }
            guard TorClient.shared.isConnected else {
                phase = .failed(String(localized: "Tor could not connect"))
                return
            }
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
            keep(Reading(coSigner: me, held: held.filter { $0.amount > 0 }, asOf: .now))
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

    func forget() {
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
    }
    #endif
}
