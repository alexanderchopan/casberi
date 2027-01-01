import Foundation
import Observation
import SwiftData

/// The Wallet Home's Spending section's READING: landed rows turned into
/// `Spending.Charge`s, converted to dollars at `WalletCash`'s rates.
///
/// Its own fetch, from a `.task`, for `SubscriptionsReading`'s
/// reason: the room's query is bounded, and a busy wallet's transfers would
/// push a month of card charges past the bound.
@Observable
@MainActor
final class SpendingReading {
    static let shared = SpendingReading()

    private(set) var reading = Spending.Reading(total: 0, earlier: nil, places: [])
    /// True once a read has finished, so the section can tell "none" from "not yet".
    private(set) var read = false
    /// **THE TILE'S READING:** the same charges over the picked
    /// window, with the recurring half told apart. Home keeps `reading`, the
    /// month with nothing split, as it was first drawn.
    private(set) var page = Spending.Reading(total: 0, earlier: nil, places: [])
    /// The window the tile stands on; Month until picked.
    private(set) var window: Spending.Window = .month
    /// **A PAST MONTH (2026-12-07):** Earlier's row opened it, so the page
    /// reads that month whole; nil is this window, so far.
    private(set) var month: Date? = nil
    /// **WHOSE:** All, or the account the search tray picked.
    /// Home's `reading` is always All.
    private(set) var scope: Spending.Scope = .all
    /// The dollar charges of the last fetch, so a window pick re-reads them
    /// with no fetch.
    private var charges: [Spending.Charge] = []
    /// **FEES:** gas on the transactions your wallets sent, one
    /// per transaction, and the sends in the same two months that carry no
    /// fee yet, so the row can say which day the fees start from.
    private var fees: [Spending.Fee] = []
    private var unpricedSends: [Date] = []
    /// **ROUND-UPS:** what the change bought, one per
    /// transaction, and the change still waiting to buy.
    private var roundUps: [Spending.RoundUp] = []
    private var roundUpsWaiting: Double = 0
    /// What you rounded up this month, in dollars (`RoundUpsLedger.month`).
    private(set) var roundUpsMonth: Double = 0
    /// Read at least once: before that a zero is not an answer.
    private(set) var isRead = false
    /// **A PLAN TRACKED BY HAND COUNTS ON ITS RENEWAL DAY:**
    /// one charge per renewal at its price, for an item only you added —
    /// nothing a card charged, which is already in `charges`. The tile's
    /// alone: Home's list is what left your accounts.
    private var tracked: [Spending.Charge] = []
    /// The merchants the Subscriptions tile believes, as `Subscriptions.key`
    /// spells them, as of the last fetch (subscriptions only; a
    /// bill whose price moves is a place).
    private var recurringKeys: Set<String> = []
    /// Whether anything could feed the tile: a card, Wise or wallet row in
    /// the last two months, or a plan tracked by hand. Empty and unfed, the
    /// tile offers its ways in; empty and fed, it says so.
    private(set) var fed = false
    /// Home's Cards: each card's month, what it owes and its
    /// offers, in the order `WalletCardRoll` draws them.
    private(set) var cards: [WalletCardRoll.Card] = []
    /// **THE MONTHS (2026-12-06):** the last six months, oldest
    /// first, for the account the tile reads.
    private(set) var months: [Spending.Month] = []

    private init() {}

    static let cardSources: [String] = [
        AppleWalletBridge.sourceName, WalletCards.privacySource,
        MetaMaskCardBridge.source, EtherFiCash.source, PlasmaOneCard.source,
        SimpleFINShape.source,
    ]
    static let walletSource = "Wallet"
    static var sources: [String] { cardSources + [WiseShape.source, walletSource] }

    /// The key the last keyed refresh ran for (docs/specs/wallet-perf-spec.md B4).
    private var refreshedFor: String?

    /// Home and Spending both start this on one key when the Wallet opens; the
    /// second is the same read of the same rows, so it leaves. A caller with
    /// no key (a sheet, a probe) always reads.
    func refresh(_ context: ModelContext, key: String) async {
        guard key != refreshedFor else { return }
        refreshedFor = key
        await refresh(context)
    }

    func refresh(_ context: ModelContext, now: Date = .now, calendar: Calendar = .current) async {
        let members = Self.sources
        // Six months back covers Statement's Earlier, and with it this
        // month and last month to date.
        let floor = calendar.date(byAdding: .month, value: -6, to: now) ?? now
        let d = FetchDescriptor<Thing>(
            predicate: #Predicate<Thing> { members.contains($0.source) && $0.capturedAt >= floor },
            sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        let things = ((try? context.fetch(d)) ?? []).live
        let raw = SpendingSource.charges(from: things)
        // **EVERY ROW IS READ BEFORE THE WAIT BELOW (2026-12-23).** The
        // rates are awaited, and a row deleted meanwhile traps on its first
        // read: a fresh install crashed at its first open, in `walletMoves`,
        // as its sample rows left. Past the wait only values are used.
        let moves = SpendingSource.walletMoves(things)
        let any = !things.isEmpty
        // The day each was tracked or last changed (`Manual.at`).
        let since = Dictionary(SubscriptionStore.shared.all.map { ($0.id, $0.at) },
                               uniquingKeysWith: { a, _ in a })
        let plans = SpendingSource.tracked(SubscriptionsReading.shared.items, since: since,
                                           from: floor, to: now, calendar: calendar)
        let codes = Set(raw.map(\.currency) + plans.map(\.currency)).subtracting(["USD"])
        let rates = codes.isEmpty ? [:] : await WalletCash.cachedRates(for: codes)
        let charges = raw.compactMap { c in
            WalletCash.usd(c.amount, c.currency, rates: rates)
                .map { Spending.Charge(place: c.place, usd: $0, at: c.at, via: c.card,
                                       app: c.app.isEmpty ? nil : c.app, wallet: c.wallet,
                                       address: c.address) }
        }
        tracked = plans.compactMap { c in
            WalletCash.usd(c.amount, c.currency, rates: rates)
                .map { Spending.Charge(place: c.place, usd: $0, at: c.at, via: Subscriptions.byYou) }
        }
        fed = any || !tracked.isEmpty
        let next = Spending.read(charges, now: now, calendar: calendar)
        if next != reading { reading = next }
        self.charges = charges
        let followed = SpendingSource.followedWallets()
        fees = Spending.walletFees(moves, own: followed)
        unpricedSends = SpendingSource.unpricedSends(moves, followed: followed)
        roundUps = Spending.walletRoundUps(moves, own: followed)
        // What Round-ups holds now, set aside on Aave.
        roundUpsWaiting = RoundUpsPot.dollars(RoundUpsPot.shown)
        readRoundUpsMonth(now: now, calendar: calendar)
        if !isRead { isRead = true }
        recurringKeys = Self.recurring()
        readPage(now: now, calendar: calendar)
        let roll = WalletCardRoll.compose(
            spends: raw.compactMap { c in
                guard let card = c.card, let usd = WalletCash.usd(c.amount, c.currency, rates: rates)
                else { return nil }
                return WalletCardRoll.Spend(card: card, app: c.app, usd: usd, at: c.at)
            },
            owed: Self.owed(),
            offers: Self.offers(context),
            now: now, calendar: calendar)
        if roll != cards { cards = roll }
        read = true
    }

    /// Open a past month's statement, or nil for this window again: re-read
    /// from the cached charges (the fetch reaches back six months), no fetch.
    func show(month: Date?, now: Date = .now, calendar: Calendar = .current) {
        guard month != self.month else { return }
        self.month = month
        if month != nil { window = .month }
        readPage(now: now, calendar: calendar)
    }

    /// **ONE PLACE'S CHARGES (2026-12-07):** the place's row opens them,
    /// newest first, in the window and the account the page reads.
    /// `asked` is the month Home's chat was asked about, whatever the page reads.
    func charges(at place: String, month asked: Date? = nil, now real: Date = .now, calendar: Calendar = .current) -> [Spending.Charge] {
        let now = Self.clock(month: asked ?? month, now: real, calendar: calendar)
        guard let (start, _, _) = Spending.bounds(asked == nil ? window : .month, now: now, calendar: calendar) else { return [] }
        let key = place.lowercased()
        let scope = self.scope
        return (charges + tracked)
            .filter { $0.place.lowercased() == key && $0.at >= start && $0.at <= now
                && scope.holds(app: $0.app, wallet: $0.wallet) }
            .sorted { $0.at > $1.at }
    }

    /// **PLACES' HISTORY (owner, 2026-12-10: "most money, most transactions,
    /// and then history of transactions"):** every charge at the page's
    /// places, newest first, in the window and the account the page reads.
    /// A plan Subscriptions believes recurs is not a place, so not here.
    func placeCharges(now real: Date = .now, calendar: Calendar = .current) -> [Spending.Charge] {
        let now = Self.clock(month: month, now: real, calendar: calendar)
        guard let (start, _, _) = Spending.bounds(window, now: now, calendar: calendar) else { return [] }
        let names = Set(page.places.map { $0.name.lowercased() })
        let scope = self.scope
        return (charges + tracked)
            .filter { names.contains($0.place.lowercased()) && $0.at >= start && $0.at <= now
                && scope.holds(app: $0.app, wallet: $0.wallet) }
            .sorted { $0.at > $1.at }
    }

    /// The clock a page is read at: now, or a past month's last second.
    static func clock(month: Date?, now: Date, calendar: Calendar = .current) -> Date {
        guard let month, let span = calendar.dateInterval(of: .month, for: month), span.end <= now
        else { return now }
        return span.end.addingTimeInterval(-1)
    }

    /// The tile's window: re-read from the cached charges, no fetch.
    func pick(_ window: Spending.Window, now: Date = .now, calendar: Calendar = .current) {
        guard window != self.window else { return }
        self.window = window
        readPage(now: now, calendar: calendar)
    }

    /// It reads your money, not one wallet's or one app's.
    var isYours: Bool {
        switch scope {
        case .all, .allBut: true
        case .wallet, .app: false
        }
    }

    /// The account the tile reads: re-read from the cached
    /// charges, no fetch.
    func narrow(_ scope: Spending.Scope, now: Date = .now, calendar: Calendar = .current) {
        guard scope != self.scope else { return }
        self.scope = scope
        readPage(now: now, calendar: calendar)
    }

    /// What Round-ups last moved into your private balance, while Home's row
    /// says so (`RoundUpsPot.savedOnHome`).
    private(set) var roundUpsSaved: Double? = {
        #if DEBUG
        if let usd = Double(UserDefaults.standard.string(forKey: "roundUpsSavedSample") ?? "") { return usd }
        #endif
        return RoundUpsPot.savedOnHome.map(RoundUpsPot.dollars)
    }()

    /// What Round-ups holds changed (a send, a Buy, a read of Aave): the
    /// figure follows now, not at the next pull, with no fetch.
    func rereadRoundUps(now: Date = .now, calendar: Calendar = .current) {
        let saved = RoundUpsPot.savedOnHome.map(RoundUpsPot.dollars)
        if saved != roundUpsSaved { roundUpsSaved = saved }
        readRoundUpsMonth(now: now, calendar: calendar)
        let holds = RoundUpsPot.dollars(RoundUpsPot.shown)
        guard holds != roundUpsWaiting else { return }
        roundUpsWaiting = holds
        readPage(now: now, calendar: calendar)
    }

    private func readRoundUpsMonth(now: Date, calendar: Calendar) {
        let sum = RoundUpsLedger.month(now: now, calendar: calendar).reduce(0) { $0 + $1.change }
        if sum != roundUpsMonth { roundUpsMonth = sum }
    }

    /// One window, read from the cached charges.
    struct Statement: Equatable {
        var page: Spending.Reading
        var months: [Spending.Month]
    }

    /// Any month's, whatever the page stands on: Home's row says this one's.
    func statement(month: Date, window: Spending.Window = .month, now: Date = .now,
                   calendar: Calendar = .current) -> Statement {
        read(month: month, window: window, now: now, calendar: calendar)
    }

    /// The month `month` names, whole, whichever window a page picked: the
    /// month's own page and Home's row say this.
    private(set) var monthly = Statement(page: Spending.Reading(total: 0, earlier: nil, places: []), months: [])

    /// "December": the month the pages read.
    var monthName: String { Self.monthName(month ?? .now) }

    /// "December", and "January 2026" once the name alone could be this year's.
    static func monthName(_ month: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let back = calendar.dateComponents([.month], from: month, to: now).month ?? 0
        return back < 12 ? month.formatted(.dateTime.month(.wide)) : month.formatted(.dateTime.month(.wide).year())
    }

    private func readPage(now real: Date, calendar: Calendar) {
        let next = read(month: month, window: window, now: real, calendar: calendar)
        let whole = window == .month ? next : read(month: month, window: .month, now: real, calendar: calendar)
        if whole != monthly { monthly = whole }
        if next.page != page { page = next.page }
        if next.months != months { months = next.months }
    }

    private func read(month: Date?, window: Spending.Window, now real: Date, calendar: Calendar) -> Statement {
        let now = Self.clock(month: month, now: real, calendar: calendar)
        let keys = recurringKeys
        let scope = self.scope
        func holds(_ app: String?, _ wallet: String?) -> Bool { scope.holds(app: app, wallet: wallet) }
        // The change waiting is your account's: All's, or your account's page.
        let yours = YourAccountDemo.shownAddress.map { scope.holds(app: nil, wallet: $0) } ?? false
        var next = Spending.read((charges + tracked).filter { holds($0.app, $0.wallet) },
                                 now: now, calendar: calendar, window: window,
                                 isRecurring: { keys.contains(Subscriptions.key($0)) },
                                 fees: fees.filter { holds(SpendingReading.walletSource, $0.wallet) },
                                 unpricedSends: scope == .all ? unpricedSends : [],
                                 roundUps: roundUps.filter { holds(SpendingReading.walletSource, $0.wallet) },
                                 roundUpsWaiting: scope == .all || yours ? roundUpsWaiting : 0)
        #if DEBUG
        // `-feesSample YES`: three networks' fees over the window's days, so
        // Fees' stacked chart can be seen on a demo that sent nothing.
        if UserDefaults.standard.bool(forKey: "feesSample") {
            let days = max(2, next.running.count)
            let rows: [(String, Double, Int)] = [("Ethereum", 14.20, 6), ("Base", 3.10, 11), ("Arbitrum", 1.45, 4)]
            next.fees = rows.map { Spending.Place(name: $0.0, usd: $0.1, count: $0.2) }
            next.feesTotal = rows.reduce(0) { $0 + $1.1 }
            next.feesRunning = rows.enumerated().map { r, row in
                Spending.FeeBand(network: row.0, running: (0..<days).map { d in
                    let step = Double((d + r) / (r + 2)) * Double(r + 2) / Double(days)
                    return row.1 * min(1, d == days - 1 ? 1 : step)
                })
            }
        }
        #endif
        let months = Spending.months((charges + tracked).filter { holds($0.app, $0.wallet) },
                                     fees: fees.filter { holds(SpendingReading.walletSource, $0.wallet) },
                                     now: real, calendar: calendar)
        return Statement(page: next, months: months)
    }

    /// What the Subscriptions tile believes: every item on it,
    /// by merchant key. A snapshot of the reading the tile's `.task` runs
    /// first; Home never needs it.
    private static func recurring() -> Set<String> {
        var keys = Set(SubscriptionsReading.shared.items.map { Subscriptions.key($0.name) })
        keys.remove("")
        return keys
    }

    /// What each Apple Wallet credit account owes and when, as FinanceKit
    /// last said it (the bridge's snapshots, never inferred).
    private static func owed() -> [WalletCardRoll.Owed] {
        let owed = AppleWalletBridge.owed
        let dues = AppleWalletBridge.dues
        return Set(owed.keys).union(dues.keys).map { name in
            WalletCardRoll.Owed(card: name, app: AppleWalletBridge.sourceName,
                                amount: owed[name]?.value, currency: owed[name]?.currency ?? "USD",
                                due: dues[name].map { Date(timeIntervalSince1970: $0) })
        }
    }

    /// CardPointers' offers still in play, on the card each is for; the
    /// row's own fields, as `CardPointersRoomSource` reads them.
    private static func offers(_ context: ModelContext) -> [WalletCardRoll.Offer] {
        let source = CardPointersRoomSource.source
        let d = FetchDescriptor<Thing>(predicate: #Predicate<Thing> { $0.source == source })
        return ((try? context.fetch(d)) ?? []).live.compactMap { thing in
            guard thing.sourceRef?.hasPrefix("cardpointers:offer:") ?? false, thing.mark != .done else { return nil }
            let card = thing.authorHandle.flatMap { $0.isEmpty ? nil : $0 } ?? source
            return WalletCardRoll.Offer(card: card, app: source, expires: thing.dueAt)
        }
    }
}

enum SpendingSource {

    /// **EACH RENEWAL OF A PLAN ONLY YOU TRACKED**, from its next
    /// renewal stepped back by its cadence — a month, a year, else its days —
    /// to `from` or the day you tracked it (`since`, by the item's
    /// `manualID`), whichever is later, none after `to`. Never before that
    /// day: a plan tracked today claims no September payment you never
    /// stated (seen on the simulator: "about the same as September"). Not
    /// the renewal date you gave either: the tray stores the NEXT renewal, a
    /// month ahead, so that floor dropped this month's charge too.
    /// An item a card or a bill also found is left out: its charges are real
    /// rows already. No price, no cadence or no next date, no charge.
    static func tracked(_ items: [Subscriptions.Item], since: [String: Date] = [:],
                        from: Date, to: Date, calendar: Calendar = .current) -> [Raw] {
        var out: [Raw] = []
        for item in items {
            guard !item.foundIn.isEmpty, item.foundIn.allSatisfy({ $0 == Subscriptions.byYou }),
                  let amount = item.amount, amount > 0,
                  let days = item.cadenceDays, days > 0, var at = item.next else { continue }
            let tracked = item.manualID.flatMap { since[$0] }.map { calendar.startOfDay(for: $0) }
            let floor = max(from, tracked ?? from)
            var steps = 0
            while at >= floor, steps < 400 {
                if at <= to { out.append(Raw(place: item.name, amount: amount, currency: item.currency, at: at)) }
                let back: Date?
                if Subscriptions.monthlyDays.contains(days) {
                    back = calendar.date(byAdding: .month, value: -1, to: at)
                } else if days >= Subscriptions.yearlyFromDays {
                    back = calendar.date(byAdding: .year, value: -1, to: at)
                } else {
                    back = calendar.date(byAdding: .day, value: -days, to: at)
                }
                guard let back else { break }
                at = back
                steps += 1
            }
        }
        return out
    }

    struct Raw {
        var place: String
        var amount: Double
        var currency: String
        var at: Date
        /// The card it went on, for Home's Cards; nil for a move that is no card's.
        var card: String? = nil
        var app: String = ""
        /// The wallet it left, lowercased: a send, or a card read off one.
        var wallet: String? = nil
        /// The address a send went to, when the place is only that address.
        var address: String? = nil
    }

    /// A card spend's card as the person knows it.
    static func cardName(forSource source: String) -> String {
        source == EtherFiCash.source ? "ether.fi Cash" : source
    }

    @MainActor
    static func charges(from things: [Thing]) -> [Raw] {
        let followed = followedWallets()
        let cards: [Raw] = things.compactMap { thing in
            guard thing.kind == .transaction else { return nil }
            switch thing.source {
            case AppleWalletBridge.sourceName, WalletCards.privacySource:
                guard SubscriptionsSource.payer(of: thing) != nil,
                      !thing.tags.contains("Pending"),
                      let amount = thing.priceValue, let currency = thing.priceCurrency,
                      let merchant = thing.transferCounterparty, !merchant.isEmpty else { return nil }
                let refund = thing.tags.contains("Refund")
                return Raw(place: merchant, amount: refund ? -abs(amount) : abs(amount),
                           currency: currency, at: thing.capturedAt,
                           card: SubscriptionsSource.payer(of: thing), app: thing.source)
            case MetaMaskCardBridge.source, EtherFiCash.source, PlasmaOneCard.source:
                // The chain names no merchant for any of the three cards, so
                // the card is the place. Plasma One's row is a day's total,
                // which a sum by place adds exactly the same.
                // A card read off a wallet the person no longer follows is
                // not theirs.
                guard CardSpendSeat.isSpend(thing, seat: thing.source),
                      thing.walletAddress.map({ followed.contains($0.lowercased()) }) ?? true,
                      let amount = thing.priceValue, let currency = thing.priceCurrency else { return nil }
                return Raw(place: thing.source, amount: abs(amount), currency: currency, at: thing.capturedAt,
                           card: cardName(forSource: thing.source), app: thing.source,
                           wallet: thing.walletAddress?.lowercased())
            // A bank's row counts only when it names a shop: a
            // transfer or a card payment off checking would count a card's
            // spend twice.
            case SimpleFINShape.source:
                guard SimpleFINShape.isShopCharge(tags: thing.tags),
                      let amount = thing.priceValue, let currency = thing.priceCurrency,
                      let merchant = thing.transferCounterparty, !merchant.isEmpty else { return nil }
                let refund = thing.tags.contains("Refund")
                // No `card`: SimpleFIN cannot say whether an account is a card
                // or a checking account, and Home's Cards must not list
                // checking as a card.
                return Raw(place: merchant, amount: refund ? -abs(amount) : abs(amount),
                           currency: currency, at: thing.capturedAt, app: thing.source)
            case WiseShape.source:
                guard thing.transferDirection == "sent",
                      !thing.tags.contains(String(localized: "Pending")),
                      !thing.tags.contains(String(localized: "Returned")),
                      let amount = thing.priceValue, let currency = thing.priceCurrency else { return nil }
                let place = thing.transferCounterparty.flatMap { $0.isEmpty ? nil : $0 } ?? WiseShape.source
                return Raw(place: place, amount: abs(amount), currency: currency, at: thing.capturedAt,
                           app: WiseShape.source)
            default:
                return nil
            }
        }
        return cards + walletCharges(things, followed: followed)
    }

    /// The wallets the person follows NOW, lowercased, each in its watched
    /// and its resolved spelling. Never the wallets the rows
    /// were read for: a wallet or Safe that was unfollowed leaves rows
    /// behind until the prune reaches them, and those were never yours.
    @MainActor
    static func followedWallets() -> Set<String> {
        WalletStore.shared.followedForms()
    }

    /// The `Wallet` rows' sends, through `Spending.walletSpends` — the one
    /// rule for which onchain sends are spending.
    @MainActor
    static func walletCharges(_ things: [Thing], followed own: Set<String>) -> [Raw] {
        Spending.walletSpends(walletMoves(things), own: own).compactMap { move in
            guard var place = move.place, let usd = move.usd else { return nil }
            // **A PLACE THAT IS ONLY AN ADDRESS (owner, 2026-12-10, of a
            // Places page of tails):** it takes the name you gave it in your
            // book, and keeps the address so its row wears the holder's face.
            var address: String?
            if let to = move.counterparty,
               place.caseInsensitiveCompare(WalletStore.shortAddress(to)) == .orderedSame {
                address = to
                if let name = AddressBook.shared.entry(for: to)?.name, !name.isEmpty,
                   !WalletStore.isAutoName(name, for: to),
                   name.caseInsensitiveCompare(place) != .orderedSame {
                    place = name
                }
            }
            return Raw(place: place, amount: usd, currency: "USD", at: move.at,
                       app: SpendingReading.walletSource, wallet: move.wallet, address: address)
        }
    }

    /// When a wallet of yours sent and the row carries no fee: landed before
    /// the fee was kept, or never priced. The Fees row says "from <day>"
    /// while a window holds one of these.
    static func unpricedSends(_ moves: [Spending.Move], followed own: Set<String>) -> [Date] {
        moves.compactMap { m in
            m.way == .sent && own.contains(m.wallet) && m.feeUSD == nil ? m.at : nil
        }
    }

    /// Every `Wallet` row as a move, the fee its sent leg carries included.
    @MainActor
    static func walletMoves(_ things: [Thing]) -> [Spending.Move] {
        things.compactMap { thing in
            guard thing.kind == .transaction, thing.source == SpendingReading.walletSource,
                  let wallet = thing.walletAddress?.lowercased() else { return nil }
            let way: Spending.Move.Way
            if thing.sourceRef?.hasPrefix("wallet:swap:") ?? false {
                way = .swap
            } else if thing.transferDirection == "sent" {
                way = .sent
            } else if thing.transferDirection == "received" || thing.transferDirection == WalletActionMark.minted {
                way = .received
            } else {
                return nil
            }
            // Every leg of one transaction opens the same explorer page.
            let tx = thing.content.isEmpty ? (thing.sourceRef ?? thing.id.uuidString) : thing.content.lowercased()
            let to = thing.counterpartyAddress?.lowercased()
            let fee = Self.fee(of: thing)
            // A sent leg's stamp is the buy; a received leg's, the token an
            // exchange buy brought back in the same transaction.
            let bought = way == .swap ? nil : Self.roundUp(of: thing)
            return Spending.Move(
                wallet: wallet, tx: tx, way: way,
                usd: thing.transferUSD, at: thing.capturedAt,
                counterparty: to,
                operation: operation(of: thing),
                machinery: way == .sent && to.map(isMachinery) ?? false,
                place: thing.transferCounterparty.flatMap { $0.isEmpty ? nil : $0 }
                    ?? thing.counterpartyAddress.map(WalletStore.shortAddress),
                feeUSD: fee?.usd, network: fee?.network,
                roundUp: bought.map { Spending.RoundUp.Bought(symbol: $0.symbol, network: $0.network) })
        }
    }

    /// Machinery is not a place you spent at: a router or an onramp trades
    /// the money back, and a card's Safe tops up a card whose spends are
    /// counted at the card. A person, an exchange's deposit address and an
    /// address nobody named are where money went.
    @MainActor
    private static func isMachinery(_ address: String) -> Bool {
        if WalletIngest.isKnownContract(address) { return true }
        switch AddressBook.shared.entry(for: address)?.kind {
        case .contract?, .safe?: return true
        default: return false
        }
    }

    // MARK: - What the read called a transaction

    /// The label a sent leg's operation fact carries. Never drawn: the
    /// action is rowless.
    static let operationLabel = "Operation"

    /// What the read (Zerion) called the transaction a SENT leg belongs to,
    /// when it was anything but a plain send — "trade", "deposit",
    /// "execute" — or nil. Stamped at landing and by the heal
    /// (`WalletIngest`), read by Spending: a send the read called a trade
    /// is half a swap whose other half never landed, never a purchase.
    static func operation(of thing: Thing) -> String? {
        thing.factList.first { $0.action == .operation }?.value
    }

    /// Stamps `operation` on a sent leg, once. A plain "send" is the
    /// absence of the fact. Returns whether the thing changed.
    @discardableResult
    static func stampOperation(_ thing: Thing, _ operation: String?) -> Bool {
        guard let operation, !operation.isEmpty, operation != "send",
              Self.operation(of: thing) == nil else { return false }
        thing.facts.append(ThingFact(operationLabel, operation, .operation).encoded)
        return true
    }

    // MARK: - What the transaction cost

    /// The gas a sent leg's transaction cost, in USD, and the network it
    /// was paid on: the `.fee` fact's value and label. Never drawn.
    static func fee(of thing: Thing) -> (usd: Double, network: String)? {
        guard let fact = thing.factList.first(where: { $0.action == .fee }),
              let usd = Double(fact.value), usd.isFinite, usd > 0, !fact.label.isEmpty else { return nil }
        return (usd, fact.label)
    }

    /// Stamps the fee on a sent leg, once; nothing for no fee or a zero one.
    /// Returns whether the thing changed.
    @discardableResult
    static func stampFee(_ thing: Thing, _ usd: Double?, network: String) -> Bool {
        guard let usd, usd.isFinite, usd > 0, !network.isEmpty, Self.fee(of: thing) == nil else { return false }
        thing.facts.append(ThingFact(network, String(usd), .fee).encoded)
        return true
    }

    // MARK: - What a round-up bought

    /// The token a sent leg's round-up bought and the network it lands on:
    /// the `.roundUp` fact's label and value. Never drawn as a fact row.
    static func roundUp(of thing: Thing) -> (symbol: String, network: String)? {
        guard let fact = thing.factList.first(where: { $0.action == .roundUp }) else { return nil }
        return (fact.label, fact.value)
    }

    /// Stamps a sent leg whose counterparty is a Relay deposit address this phone
    /// paid a round-up to (`RoundUps.depositTargets()`, read once by the
    /// caller), once. Returns whether the thing changed.
    @discardableResult
    static func stampRoundUp(_ thing: Thing, to counterparty: String?,
                             deposits: [String: RoundUps.Target]) -> Bool {
        guard let counterparty, !deposits.isEmpty, Self.roundUp(of: thing) == nil,
              let target = deposits[counterparty.lowercased()] else { return false }
        return stampRoundUp(thing, symbol: target.symbol, network: target.network)
    }

    /// Stamps the buy by its token and network, once (the demo's rows).
    @discardableResult
    static func stampRoundUp(_ thing: Thing, symbol: String, network: String) -> Bool {
        guard !symbol.isEmpty, !network.isEmpty, Self.roundUp(of: thing) == nil else { return false }
        thing.facts.append(ThingFact(symbol, network, .roundUp).encoded)
        return true
    }
}
