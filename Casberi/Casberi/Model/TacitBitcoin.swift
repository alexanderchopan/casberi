import Foundation
import Observation

/// **TACIT ON BITCOIN, A WALLET YOU FOLLOW.** The key that opens your Tacit
/// account has an address on Bitcoin too, Tacit's first home, and may hold
/// TAC, bitcoin and other Tacit tokens there. Casberi makes no Bitcoin
/// transaction, so none of it can move from here, and a card lists only what
/// can: it stands in Following, by itself, once a reading finds something,
/// and never in Tacit's card, Private, Public or Home's total. Unfollowed
/// once, it stays gone and is not read again.
@MainActor
@Observable
final class TacitBitcoin {
    static let shared = TacitBitcoin()

    struct Token: Codable, Equatable, Identifiable {
        let name: String
        let amount: Double
        var id: String { name }
    }

    /// What one opening of Tacit found at its Bitcoin address. Amounts only:
    /// no key and no note.
    struct Held: Codable, Equatable {
        let address: String
        let tac: Double
        /// Bitcoin in outputs that carry no Tacit note.
        let btc: Double
        /// Sats in the outputs that do: they hold the tokens, so they are
        /// left out of the bitcoin.
        let noteSats: Int
        let tokens: [Token]
        let asOf: Date

        /// Worth a place in Following: any token, or more bitcoin than the
        /// dust a stranger can send to an address.
        var isSomething: Bool { tac > 0 || !tokens.isEmpty || btc * 100_000_000 > Double(BitcoinBridge.dustSats) }
    }

    /// One line of its page.
    struct Line: Identifiable {
        let symbol: String
        let amount: Double
        /// nil when no price is known: the amount is the figure.
        let usd: Double?
        /// When the amount was read, for one that only opening Tacit reads
        /// again and that was not read today.
        let read: Date?
        var id: String { symbol }
    }

    nonisolated private static let heldKey = "tacit.bitcoin.held.v1"
    nonisolated private static let leftKey = "tacit.bitcoin.unfollowed.v1"

    private var held: [String: Held]
    /// Just followed by itself: said once, as it happens (`TacitBitcoinArrival`).
    var arrived: String?

    private init() {
        held = UserDefaults.standard.data(forKey: Self.heldKey)
            .flatMap { try? JSONDecoder().decode([String: Held].self, from: $0) } ?? [:]
    }

    /// Whether a followed address is Tacit's own on Bitcoin.
    nonisolated static func isIt(_ address: String) -> Bool {
        address.lowercased().hasPrefix("bc1")
            && WalletStore.shared.addresses.contains { $0.tacit == true && WalletWatch.sameAddress($0.address, address) }
    }

    // MARK: - Unfollowed

    /// The Tacit addresses you stopped following, on this phone.
    nonisolated static func wasLeft(_ address: String) -> Bool {
        (UserDefaults.standard.stringArray(forKey: leftKey) ?? []).contains(address.lowercased())
    }

    /// Stopping, and following again by hand or by Undo.
    nonisolated static func setLeft(_ address: String, _ left: Bool) {
        var all = Set(UserDefaults.standard.stringArray(forKey: leftKey) ?? [])
        if left { all.insert(address.lowercased()) } else { all.remove(address.lowercased()) }
        UserDefaults.standard.set(all.sorted(), forKey: leftKey)
    }

    // MARK: - Reading

    /// Runs as Tacit opens, the one time its key is there to read with. An
    /// address you stopped following, here or on another device, is not
    /// asked about at all.
    func read() async {
        guard !DemoMode.isActive, let address = try? await TacitEngine.shared.bitcoinAddress(),
              !Self.wasLeft(address), !WalletStore.shared.wasUnfollowedElsewhere(address),
              let found = await TacitPocket.bitcoinSide(address) else { return }
        take(found)
    }

    private func take(_ found: Held) {
        let here = WalletStore.shared.addresses.contains { WalletWatch.sameAddress($0.address, found.address) }
        guard found.isSomething || here else { return }
        held[found.address.lowercased()] = found
        keep()
        WalletStore.shared.followTacitOnBitcoin(found.address)
        if !here { arrived = found.address }
    }

    private func keep() {
        if let data = try? JSONEncoder().encode(held) { DefaultsWrite.set(data, forKey: Self.heldKey) }
    }

    /// Tacit is forgotten: its address and its reading go too. That is not
    /// you unfollowing it, so it comes back with the account.
    func forget() {
        WalletStore.shared.dropTacitOnBitcoin()
        held = [:]
        keep()
    }

    // MARK: - Showing

    /// What it holds, dollars first. The bitcoin is the explorer's latest
    /// figure; the tokens are the last opening's.
    func lines(_ address: String) -> [Line] {
        let found = held[address.lowercased()]
        let tacit = TacitAccount.shared
        let read = found.flatMap { Calendar.current.isDateInToday($0.asOf) ? nil : $0.asOf }
        var out: [Line] = []
        if let tac = found?.tac, tac > 0 {
            out.append(Line(symbol: "TAC", amount: tac, usd: tacit.tacPrice.map { tac * $0 }, read: read))
        }
        let btc = BitcoinBridge.cachedBalanceSats(for: address)
            .map { Double(max(0, $0 - (found?.noteSats ?? 0))) / 100_000_000 } ?? found?.btc ?? 0
        if btc > 0 {
            out.append(Line(symbol: "BTC", amount: btc, usd: tacit.usd(coin: "BTC", 1).map { btc * $0 }, read: nil))
        }
        out += (found?.tokens ?? []).map {
            Line(symbol: $0.name, amount: $0.amount, usd: tacit.usd(coin: $0.name, $0.amount), read: read)
        }
        return out.sorted { ($0.usd ?? -1) > ($1.usd ?? -1) }
    }

    /// The dollars of the lines that have a price; nil when none has.
    func usd(_ address: String) -> Double? {
        let priced = lines(address).compactMap(\.usd)
        return priced.isEmpty ? nil : priced.reduce(0, +)
    }

    #if DEBUG
    /// The published BIP 173 example, nobody's wallet.
    nonisolated static let sampleAddress = "bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4"

    /// `-tacitBitcoinSample 40`: TAC on Bitcoin on the demo, nothing read.
    func sample(tac: Double) {
        take(Held(address: Self.sampleAddress, tac: tac, btc: 0.0021, noteSats: 0,
                  tokens: [.init(name: "tETH", amount: 0.05)], asOf: .now.addingTimeInterval(-2 * 86_400)))
    }
    #endif
}
