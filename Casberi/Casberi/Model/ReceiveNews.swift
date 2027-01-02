import Foundation
import SwiftData

/// **WHAT REACHED A PRIVATE ADDRESS, AND WHERE IT STANDS.** Privacy Pools'
/// one-time addresses each keep what came to them (`FreshReceive`), and the
/// address Tacit makes keeps what waits for you to finish it
/// (`StarfishReceive`). Read here as the one line the Private card says, newest
/// first. The public account's, and a payment inside Aztec or Tacit, come from
/// `ReceiveArrivals`: those are yours the moment they are seen.
@MainActor
enum ReceiveNews {
    /// How many addresses back are still spoken of.
    private static let most = 3

    /// Every one-time address looked at at once (a failed move is tried
    /// again), then every 15 s, and the ASP asked, until the task ends.
    static func watch(context: ModelContext) async {
        guard !DemoMode.isActive else { return }
        let book = FreshReceive.shared
        await book.check(context: context, force: true)
        await PrivateMoneyStore.shared.refresh(force: true)
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(15))
            guard !Task.isCancelled else { return }
            await book.check(context: context)
            await PrivateMoneyStore.shared.refresh()
        }
    }

    /// The addresses with something to say, newest first.
    static var live: [FreshAddress.Entry] {
        let book = FreshReceive.shared, chain = book.network?.chainId
        return book.entries
            .filter { chain == nil || $0.network == chain }
            .filter { entry in
                // Money paid there on Base or Robinhood has its own word.
                if book.homeMoving[entry.id] != nil || book.homeNeedsGas[entry.id] != nil { return true }
                return switch entry.state {
                case .waiting: false
                // Dust is not an arrival. Holdings' own floor.
                case .tooLittle(let amount), .failed(let amount), .needsGas(let amount):
                    !FreshAddress.isDust(amount, symbol: entry.token)
                // Not known, it is spoken of only while it can still be true:
                // a pool's note that is gone was spent, and Railgun's hour
                // is long over a day on.
                case .moved: isPrivate(entry).map { !$0 }
                    ?? (FreshTx.railgunToken(symbol: entry.token) != nil && Date.now.timeIntervalSince(entry.made) < 86_400)
                default: true
                }
            }
            .sorted { ($0.made, $0.index) > ($1.made, $1.index) }
            .prefix(most)
            .map { $0 }
    }

    /// Whether what came to this address is in and yours to use. Nil where
    /// that is not known.
    static func isPrivate(_ entry: FreshAddress.Entry) -> Bool? {
        guard case .moved(_, let tx) = entry.state else { return false }
        if FreshTx.railgunToken(symbol: entry.token) != nil {
            // Railgun lists a token moved in after about an hour: until then
            // it is waiting there.
            let railgun = RailgunHoldings.shared
            guard railgun.readAt != nil else { return nil }
            // Refused by its screening: never private, and not waiting.
            if railgun.pendingShown.contains(where: { $0.symbol.uppercased() == entry.token.uppercased() && railgun.blockedUnits($0) != "0" }) { return nil }
            guard let waiting = railgun.waiting else { return true }
            return waiting.symbol.map { $0.uppercased() != entry.token.uppercased() } ?? false
        }
        return PrivateMoneyStore.shared.notes.first { $0.tx == tx }.map { $0.status == .approved }
    }

    /// The same for the address `id`, as the line that says it is.
    static func settled(_ said: ReceiveWords.News) -> ReceiveWords.News? {
        guard let entry = FreshReceive.shared.entries.first(where: { $0.id == said.id }), isPrivate(entry) == true else { return nil }
        var now = said
        now.stage = .isPrivate
        return now
    }

    /// What the card may say, newest first. `pays`: an account of yours can
    /// send ETH. `short`: failed moves whose address is short of it.
    static func all(pays: Bool, short: Set<String>) -> [ReceiveWords.News] {
        guard !DemoMode.isActive else { return [] }
        let book = FreshReceive.shared
        var out: [ReceiveWords.News] = live.map { entry in
            .init(id: entry.id, place: place(entry, book), token: token(entry, book), figure: figure(entry),
                  stage: stage(entry, book, pays: pays, short: short))
        }
        // Money at the address Tacit makes, which you finish.
        let tacit = TacitStarfish.shared
        out += tacit.moves.filter { $0.kind == .paidIn && tacit.shown($0) && TacitTide.pool(named: $0.symbol) == nil }.map { m in
            .init(id: m.id, place: "tacit", token: m.symbol, figure: TacitStarfish.amountText(m.ready ?? 0, m.symbol), stage: .toFinish)
        }
        // One look reads them all, whichever place they go into.
        if let failure = book.failure {
            out += ["pools", "railgunOpen"].map { .init(id: "look." + $0, place: $0, token: "", figure: "", stage: .unread(failure)) }
        }
        return out
    }

    /// Failed moves whose address is short of ETH for its gas.
    static func readShort() async -> Set<String> {
        var short: Set<String> = []
        for entry in live {
            guard case .failed = entry.state, entry.symbol != nil else { continue }
            if await FreshReceive.shared.gasToPay(entry) != nil { short.insert(entry.id) }
        }
        return short
    }

    /// Where it goes in: the address is one, and the token decides.
    private static func place(_ entry: FreshAddress.Entry, _ book: FreshReceive) -> String {
        guard book.homeMoving[entry.id] == nil, book.homeNeedsGas[entry.id] == nil,
              FreshTx.railgunToken(symbol: entry.token) != nil else { return "pools" }
        return "railgunOpen"
    }

    private static func token(_ entry: FreshAddress.Entry, _ book: FreshReceive) -> String {
        // A dollar paid on Base or Robinhood is not in the entry yet.
        if let waiting = book.homeNeedsGas[entry.id]?.split(separator: "|").first { return String(waiting) }
        return book.homeMoving[entry.id] != nil ? "" : entry.token
    }

    private static func stage(_ entry: FreshAddress.Entry, _ book: FreshReceive, pays: Bool, short: Set<String>) -> ReceiveWords.News.Stage {
        if let waiting = book.homeNeedsGas[entry.id] {
            let parts = waiting.split(separator: "|").map(String.init)
            let network = parts.count > 1 ? parts[1] : "Base"
            return parts.count > 2 ? .stays(on: network) : .needsETHOn(network)
        }
        if let from = book.homeMoving[entry.id] { return .crossing(from: from) }
        let railgun = FreshTx.railgunToken(symbol: entry.token) != nil
        switch entry.state {
        // Nothing said of an address nothing reached (`live`).
        case .waiting, .moving, .sent: return .goingIn(hour: railgun)
        case .moved(_, let tx):
            // Nobody waits on you, unless it was refused.
            return !railgun && PrivateMoneyStore.shared.notes.first { $0.tx == tx }?.status == .rejected ? .refused : .goingIn(hour: railgun)
        case .tooLittle: return .tooLittle(least: least(entry.token))
        case .failed: return entry.symbol != nil && short.contains(entry.id) ? .needsETH(pays: pays) : .notMoved
        // USDC with no ETH for its gas, and too little private ETH to pay it.
        case .needsGas: return .needsETH(pays: pays)
        }
    }

    private static func least(_ token: String) -> String? {
        ReceiveWords.least(FreshTx.railgunToken(symbol: token) == nil ? "pools" : "railgunOpen", .open([token]), token: token, ReceivePlaces.terms)?.words
    }

    /// "50 USDC": a dollar at cents, anything else at four places.
    private static func figure(_ entry: FreshAddress.Entry) -> String {
        let symbol = entry.token
        let amount: String
        switch entry.state {
        case .waiting: return symbol
        case .moving(let a), .moved(let a, _), .tooLittle(let a), .failed(let a), .needsGas(let a), .sent(let a, _, _, _, _): amount = a
        }
        let decimals = FreshTx.railgunToken(symbol: symbol)?.decimals ?? (symbol == "USDC" ? 6 : 18)
        let dollar = ["USDC", "USDG", "USDT", "DAI"].contains(symbol)
        return PrivateMoney.number(amount, decimals: decimals, places: dollar ? 2 : 4).map { "\($0) \(symbol)" } ?? symbol
    }
}
