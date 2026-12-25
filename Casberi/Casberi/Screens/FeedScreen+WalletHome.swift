import SwiftUI

/// The Wallet's shared row parts: the accounts list's rows and its Rename,
/// the ways in, a subscription's and a place's row, the moves filter.
///
/// **HOME'S FIVE SHORT LISTS ARE DELETED:**
/// Home is the overview, five doors (`FeedScreen+WalletPages.swift`); the
/// transactions are Activity's, Subscriptions and the places Spending's,
/// Cards' asks Needs you's, and the accounts Following's.
extension FeedScreen {

    /// Rows a Home section shows before its door.
    static let walletHomeCap = 5

    /// What happened, without the states (`MoneyReceipt.isState`): the one
    /// filter Transactions and the history behind its door share.
    /// A Privacy Pools deposit your own private move already says is left
    /// out too: one move, one row (`MoneyReceipt.privateTwins`).
    static func walletMoves(_ things: [Thing]) -> [Thing] {
        let moves = things.filter {
            !MoneyReceipt.isState(source: $0.source, ref: $0.sourceRef) && !MoneyReceipt.isOffer(ref: $0.sourceRef)
        }
        let twins = MoneyReceipt.privateTwins(moves.map { ($0.sourceRef, $0.content) })
        guard !twins.isEmpty else { return moves }
        return moves.enumerated().filter { !twins.contains($0.offset) }.map(\.element)
    }

    /// Home's lists in order, for the pill.
    static var walletHomeNames: [String] {
        [overviewName, accountsName, needsYouGroup, subscriptionsName, spendingName, cardsName, transactionsName]
    }

    static func walletHomeGlyph(_ name: String) -> String {
        switch name {
        // The pinned copy of Overview's name asks here too, so it wears the
        // card's own glyph, not the default.
        case overviewName: return ScopeTileGlyph.home
        case accountsName: return ScopeTileGlyph.accounts
        case needsYouGroup: return ScopeTileGlyph.alerts
        case subscriptionsName: return ScopeTileGlyph.subscriptions
        case spendingName: return ScopeTileGlyph.spending
        case cardsName: return ScopeTileGlyph.cards
        default: return ScopeTileGlyph.activity
        }
    }

    static var accountsName: String { String(localized: "Accounts") }
    static var subscriptionsName: String { String(localized: "Subscriptions") }
    static var spendingName: String { String(localized: "Spending") }
    static var cardsName: String { String(localized: "Cards") }
    static var transactionsName: String { String(localized: "Transactions") }

    // MARK: - Overview

    // MARK: - Accounts

    /// This phone's own account, or the demo's while the demo is on.
    static func isYourAccount(_ address: String) -> Bool {
        YourAccountDemo.isYours(address)
    }

    /// Through the watched wallet's own rename, which names the address in
    /// the book too, so the name is the name everywhere it is drawn. Your
    /// own account's blank goes back to "You"; any other's to the
    /// short address.
    func saveWalletName() {
        guard let address = walletNaming else { return }
        let draft = walletNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = draft.isEmpty && Self.isYourAccount(address) ? WalletStore.yourAccountName : draft
        // Only your Casberi account is yours.
        if !Self.isYourAccount(address), WalletWhose.reservedName(name) {
            chrome.flash(String(localized: "Pick another name"), detail: String(localized: "Only your Casberi account is Yours"), tone: .failure)
            return
        }
        if let watched = wallet.addresses.first(where: { WalletWatch.sameAddress($0.address, address) }) {
            wallet.rename(watched.id, to: name)
        } else if !name.isEmpty {
            AddressBook.shared.setName(name, for: address)
        }
        walletNaming = nil
    }

    /// The two ways in, on the Accounts header (the one row
    /// grew; the Feed's Wallet section that shared them is gone): the tray that follows an
    /// address, and the catalogue landed on its Wallet card — 24 apps, too
    /// many for a menu, so the one door to the catalogue as Social's
    /// More social apps is.
    ///
    /// **Create an account leads** while this phone
    /// has no account of its own: Move, where it is made — or, when iCloud
    /// Keychain holds one's recovery key, taken back.
    var walletAccountAdds: [SectionAdd] {
        var adds: [SectionAdd] = []
        if YourAccountDemo.shownAddress == nil {
            adds.append(SectionAdd(label: String(localized: "Create an account"),
                                   glyph: ScopeTileGlyph.move) { chrome.moveTray = true })
        }
        return adds + [SectionAdd(label: String(localized: "Follow a wallet"),
                    glyph: ScopeTileGlyph.wallets) { feedSheet = .walletFollow },
         SectionAdd(label: String(localized: "Connect an app"),
                    glyph: ScopeTileGlyph.apps) {
            route.openCategory = CategoryFold.walletRoom
            route.present(.apps)
        }]
    }

    static var overviewName: String { String(localized: "Overview") }
    // MARK: - Subscriptions

    // MARK: - Cards

    static func cardOffersWords(_ count: Int) -> String {
        count == 1 ? String(localized: "1 offer") : String(localized: "\(count) offers")
    }

    /// One line per card: what it owes and when, its offers and when the
    /// first ends, else how many purchases this month.
    static func cardLine(_ card: WalletCardRoll.Card, mask: String?) -> String {
        var parts: [String] = []
        if let due = card.due {
            if let owed = card.owed {
                parts.append(String(localized: "\(mask ?? CardSpendRoom.money(owed, code: card.owedCurrency)) due \(WalletSubscriptionRow.day(due))"))
            } else {
                parts.append(String(localized: "Due \(WalletSubscriptionRow.day(due))"))
            }
        } else if let owed = card.owed {
            parts.append(String(localized: "\(mask ?? CardSpendRoom.money(owed, code: card.owedCurrency)) owed"))
        }
        if card.offers > 0 {
            if let ends = card.offerEnds {
                parts.append(String(localized: "\(cardOffersWords(card.offers)), first ends \(WalletSubscriptionRow.day(ends))"))
            } else {
                parts.append(cardOffersWords(card.offers))
            }
        }
        if parts.isEmpty {
            parts.append(card.purchases == 0 ? String(localized: "Nothing this month")
                                             : spendingTimes(card.purchases))
        }
        return parts.joined(separator: " · ")
    }

    /// The live things behind a list's rows, in order.
    static func things(_ rows: [FeedRow]) -> [Thing] {
        rows.compactMap { row in
            if case .single(let item) = row.kind { return item.live }
            return nil
        }
    }

    /// A tile's press: its list's name comes to the top, where the pill
    /// takes it over, and brightens once — the Feed's landing,
    /// the section's identity first, then its name, as `settleFeedJump` does.
    func walletHomeJump(_ name: String) {
        Task { @MainActor in
            // The Feed's landing: at once, settled over a few passes.
            for pass in 0..<Self.landingPasses {
                if pass > 0 { try? await Task.sleep(for: .milliseconds(70)) }
                panelScrollTarget = Self.sectionID(name)
                await Task.yield()
            }
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(DS.Motion.standard) { landedSection = name }
            try? await Task.sleep(for: .milliseconds(900))
            withAnimation(DS.Motion.fade) { landedSection = nil }
        }
    }

    // MARK: - Spending

    /// Re-read when the room's rows change, the demo flips, or its pour
    /// lands (`walletSubscriptionsKey` carries `DemoPoured`).
    var walletSpendingKey: String { "\(DemoMode.isActive)|\(walletSubscriptionsKey)" }

    /// "$3,410 in October" / "$612 this week".
    static func spendingTotal(_ reading: Spending.Reading, window: Spending.Window = .month,
                              now: Date = .now, mask: String?) -> String {
        let money = mask ?? AppleWalletRoom.money(reading.total, "USD")
        switch window {
        case .month: return String(localized: "\(money) in \(now.formatted(.dateTime.month(.wide)))")
        case .week:  return String(localized: "\(money) this week")
        }
    }

    /// "$280 less than this point in September", or nil under Hide balances
    /// or with nothing read last window.
    static func spendingCompare(_ reading: Spending.Reading, window: Spending.Window = .month,
                                now: Date = .now, mask: String?) -> String? {
        guard mask == nil, let earlier = reading.earlier else { return nil }
        return spendingAgainst(reading.total, earlier: earlier, window: window, now: now,
                               point: true)
    }

    /// **THE PACE NAMES THE GREY LINE:** the last window whole,
    /// in the statement's own words — "$970 in October" / "$212 last week".
    /// Last month is not a goal, so nothing is "left to match" (user,
    /// 2026-11-14): the two totals stand and the lines compare them. nil
    /// under Hide balances or with nothing read in the last window.
    static func spendingPace(_ reading: Spending.Reading, window: Spending.Window = .month,
                             now: Date = .now, mask: String?) -> String? {
        guard mask == nil, let whole = reading.lastWhole, whole >= 1 else { return nil }
        let money = AppleWalletRoom.money(whole, "USD")
        switch window {
        case .month: return String(localized: "\(money) in \(spendingLastWindow(window, now: now))")
        case .week:  return String(localized: "\(money) last week")
        }
    }

    /// The last window's name as the lines say it: "September" / "last week".
    static func spendingLastWindow(_ window: Spending.Window, now: Date = .now) -> String {
        switch window {
        case .month:
            let last = Calendar.current.date(byAdding: .month, value: -1, to: now) ?? now
            return last.formatted(.dateTime.month(.wide))
        case .week:
            return String(localized: "last week")
        }
    }

    /// "$64 more than September" / "$12 less than this point in September"
    /// / "about the same as September" (within `spendingSameShare`, honesty: a
    /// change that rounds to nothing has no word). `point` adds "this point
    /// in", the reading's own clause; a place's row leaves it out.
    static func spendingAgainst(_ now_: Double, earlier: Double, window: Spending.Window,
                                now: Date = .now, point: Bool) -> String {
        let last = spendingLastWindow(window, now: now)
        // "This time", the one phrase Statement, Places and Transactions all
        // say it in (polish sweep, 2026-12-07: three wordings, one wrapping).
        let name = point && window == .month ? String(localized: "this time in \(last)")
                 : point ? String(localized: "this time \(last)") : last
        let diff = now_ - earlier
        if abs(diff) < 1 || abs(diff) <= max(now_, earlier) * spendingSameShare {
            return String(localized: "about the same as \(name)")
        } else if diff < 0 {
            return String(localized: "\(AppleWalletRoom.money(-diff, "USD")) less than \(name)")
        } else {
            return String(localized: "\(AppleWalletRoom.money(diff, "USD")) more than \(name)")
        }
    }

    /// Within a tenth, the two read as the same.
    static let spendingSameShare = 0.10

    static func spendingTimes(_ count: Int) -> String {
        count == 1 ? String(localized: "Once") : String(localized: "\(count) times")
    }
}
