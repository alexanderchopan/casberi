import Foundation

/// CoinPaprika's two keyless reads for a coin's page kept as a link: the ticker
/// (price, day move, cap, volume) and the historical ticks its chart draws.
@MainActor
enum CoinWatch {

    // MARK: - CoinPaprika's reads

    /// The coin's ticker, or nil when CoinPaprika did not answer one.
    nonisolated static func ticker(id: String) async -> CoinFollow.Ticker? {
        CoinFollow.ticker(from: await IngestSupport.getJSON(CoinFollow.tickerURL(id)))
    }

    /// The coin's chart for a range, or nil when the range is not served (the
    /// hour) or the ticks did not answer: the chart then says the range is
    /// missing rather than drawing it from anything else. The figure is the
    /// ticker's live price when it answered, and the move is measured against
    /// it (`StockChart`'s rule: the percentage is about the number on screen).
    nonisolated static func chart(id: String, range: TokenRange) async -> TokenChart? {
        guard let url = CoinFollow.historyURL(id, range: range.rawValue, now: .now) else { return nil }
        async let history = IngestSupport.getJSON(url)
        async let tick = Self.ticker(id: id)
        let closes = CoinFollow.closes(from: await history)
        guard closes.count >= 2, let first = closes.first, let last = closes.last, first > 0
        else { return nil }
        let quote = await tick
        let price = quote?.price ?? last
        return TokenChart(closes: closes, price: price, change: (price - first) / first,
                          marketCap: quote?.marketCap)
    }
}
