import SwiftUI

/// What a private move costs, in dollars and its parts (Railgun's
/// `RailgunMove.Cost`, one shape for both private balances).
struct PrivateCost: Equatable {
    struct Part: Equatable, Hashable { let words: String; let figure: String; var brand: String? }
    let usd: Double
    let parts: [Part]

    /// A part's own figure, in dollars as the total over it is, so the lines
    /// add up: a token's digits beside a percentage beside dollars did not.
    static func figure(_ usd: Double) -> String {
        usd < 0.01 ? String(localized: "under $0.01")
            : usd.formatted(.currency(code: "USD").precision(.fractionLength(2)))
    }

    /// The demo's gas price and ETH, one for the table and every page it
    /// opens: each had its own, so a move cost one thing and then another.
    static let sampleGasWei = Decimal(300_000_000)
    static let sampleETH: Double = 3_000
    static var sampleGasUSD: Double { NSDecimalNumber(decimal: sampleGasWei).doubleValue / 1e18 * sampleETH }

    /// The Cost row's figure: "about $0.39", or "under $0.01".
    var amount: String {
        usd < 0.01 ? String(localized: "under $0.01")
            : String(localized: "about \(usd.formatted(.currency(code: "USD").precision(.fractionLength(2))))")
    }
}

/// **COST IS A ROW (retiring the line that unfolded and
/// the door on the fee; user: "these detail menus on all our move
/// actions are sloppy. they are hard to access and janky").** Under a
/// sentence's choices, in their shape: the name grey, the figure at their
/// size, and a door's chevron, because it opens a list in the page and
/// never a menu. Nothing unfolds: the foot is the same height before and
/// after.
struct MoveCostRow: View {
    var name: String = String(localized: "Cost")
    let value: String
    var lead: MoveFactLead = .symbol("dollarsign")
    let act: () -> Void

    var body: some View {
        Button {
            act()
            DSHaptic.selection()
        } label: {
            // A fact among the facts; its list takes the
            // rows' place, so it wears a door's chevron.
            MoveReceiptRow(title: MoveDeckFacts.opening(value), sub: name, door: true) { MoveFactMark(lead: lead) }
                .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityHint(Text("Shows what it costs"))
    }
}

/// **THE COST'S OWN LIST.** It takes the rows' place in the
/// page: its name at its head closes it, as every list's does, with the
/// figure beside it, then what the figure is made of.
struct MoveCostList<Rows: View>: View {
    var name: String = String(localized: "Cost")
    var value: String?
    var ink: Color = DS.moveInk
    let close: () -> Void
    @ViewBuilder let rows: () -> Rows

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: DS.Space.s2) {
                MoveListBack(name: name, ink: ink) {
                    close()
                    DSHaptic.selection()
                }
                Spacer(minLength: DS.Space.s2)
                if let value {
                    Text(verbatim: value).dsText(.heading20).foregroundStyle(DS.textPrimary)
                        .monospacedDigit().lineLimit(1)
                }
            }
            rows()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// **A PRIVATE SENTENCE'S ROWS, WITH ITS COST (amended later;
/// user, 2026-12-04: "why does send put its cost data behind a chevron?").**
/// The page's own rows, then the total, then what it is made of, each a row:
/// the receipt has the room, so nothing opens.
struct MoveCostRows<Rows: View>: View {
    /// Nil while there is nothing to cost: no row.
    let cost: PrivateCost?
    var lead: MoveFactLead = .symbol("dollarsign")
    @ViewBuilder let rows: () -> Rows

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            rows()
            if let cost { MoveDeckFacts(facts: facts(cost)).transition(.opacity) }
        }
        .animation(DS.Motion.standard, value: cost == nil)
    }

    private func facts(_ cost: PrivateCost) -> [MoveDeckFacts.Fact] {
        let name = String(localized: "Cost")
        // One part is the whole cost: said on its line, never a second row.
        if cost.parts.count == 1 {
            // It is the total, so it wears the total's $ (user, 2026-12-05:
            // "why would this have a globe instead of a dollar sign").
            return [.init(name: cost.parts[0].words, value: cost.amount, lead: .symbol("dollarsign"))]
        }
        return [.init(name: name, value: cost.amount, lead: .symbol("dollarsign"))]
            // The parts are what the cost is made of, grey under the total,
            // never three charges side by side (review item 5).
            + cost.parts.map { .init(name: $0.words, value: $0.figure, ink: DS.textSecondary, lead: $0.brand.map { .brand($0) } ?? lead) }
    }
}

/// **THE FOOT'S ONE THING (amended later).** A private
/// move's foot holds one thing at a time over its act: what the move buys
/// you while it is ready ("Private in about an hour"), the steps while it
/// works and after (`PrivateStepRows`), or the warming row while the
/// balance is read (`PrivateWarmingRow`). The cost is a row above
/// (`MoveCostRow`); where no price makes a dollar figure, `fallback` (the
/// old words: Shield's percentage, how long) stands here. Never a control.
struct PrivateCostNote: View {
    let cost: PrivateCost?
    let tail: String?
    let fallback: String

    private var words: String? {
        guard cost != nil else { return fallback.isEmpty ? nil : fallback }
        return tail.map { $0.prefix(1).localizedUppercase + $0.dropFirst() }
    }

    var body: some View {
        if let words {
            Text(verbatim: words).dsText(.body20).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, DS.Space.s2)
        }
    }
}

/// "Getting your private balance ready · 12 s": the foot while a private
/// balance is read, real seconds with a spinner, never a bar (ruled;
/// Railgun's words).
struct PrivateWarmingRow: View {
    let since: Date
    /// The first sync on this phone: it builds what later syncs
    /// keep, so it says so, how far it is, and that only leaving the app
    /// stops it (iOS pauses the engine in the background, never a sheet).
    var firstTime = false
    var percent: Int? = nil
    /// Railgun's catch-up after the first: it updates what is kept (user,
    /// 2026-11-18: "it should say something like that re re-sync").
    var railgun = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let seconds = max(0, Int(context.date.timeIntervalSince(since).rounded()))
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                HStack(spacing: DS.Space.s2) {
                    DSSpinner(size: .small)
                    Text(verbatim: firstTime
                         ? (percent.map { String(localized: "Setting up Privacy Pools · \($0)%") }
                            ?? String(localized: "Setting up Privacy Pools · \(seconds) s"))
                         : railgun ? String(localized: "Updating Railgun · \(seconds) s")
                         : String(localized: "Getting Privacy Pools ready · \(seconds) s"))
                        .dsText(.body20).foregroundStyle(DS.textSecondary).monospacedDigit()
                    Spacer(minLength: 0)
                }
                if firstTime {
                    Text("Only once. Close this, not Casberi.")
                        .dsText(.body20).foregroundStyle(DS.textSecondary)
                }
            }
            .frame(minHeight: DS.Hit.min)
        }
    }
}
