import Foundation

/// The wallet room's SCOPE — which of its pages is on screen.
///
/// **FIVE TILES, EVERY LIST BEHIND A DOOR (user: "i want to totally
/// refactor wallet. it has the right things, but has redundancy, shows too
/// much"; Markets since deleted).** The tiles are Home · Holdings ·
/// Activity · Spending, and each answers one question:
///
///   • **Home** is the overview: the balance and its line, then five doors —
///     Your account, Following, Needs you, Permissions, Threats.
///   • **Activity** is the stream: every transaction by day.
///   • **Holdings** is what the money is: Accounts, Tokens, Positions, Apps,
///     NFTs, each a door.
///   • **Spending** is a reading of Activity: Subscriptions, Places, Fees,
///     Round-ups.
///
/// Security is deleted (user: "we will break those out into what they are"):
/// your account's controls are Your account's, approvals and delegations are
/// Permissions, the three kinds of flagged transfer are Threats, and a Safe
/// signature waiting on you is a Needs you row.
///
/// **A PAGE IS A SCOPE WITH NO TILE.** Subscriptions was the first;
/// every door opens one. A page names the page it opened from (`parent`), and
/// its title's category word goes back there.
///
/// **ORDER is the publication's, and the tiles DRAW it (amending
/// the tile order for the Wallet: `keepsOrder`)**: Home · Holdings · Activity ·
/// Spending. The self-test pins both.
///
/// Foundation-only by design: `scripts/wallet-section-selftest.sh` compiles it
/// WHOLE and unmodified.
enum WalletSection: String, CaseIterable, Identifiable, Sendable {
    // ── The tiles ────────────────────────────────────────────────────────────
    case home
    /// Every transaction by day, pending first.
    case activity
    /// A reading of Activity: subscriptions, places, fees.
    case spending

    // ── Home's doors ─────────────────────────────────────────────────────────
    /// The account the app made you, and its controls.
    case yourAccount
    /// Every other account the Wallet reads, where you add, rename and remove.
    case following
    /// Every ask, from every page.
    case needsYou
    /// Approvals and delegations: who can spend from you.
    case permissions
    /// Address poisoning, fake tokens, fake transfers.
    case threats
    /// The tokens you watch, open on Home and all of them here.
    case watchlist
    /// One watched token: its price, its chart, what you hold of it.
    case watchedToken
    /// One wallet you follow, on its own page: what it did since
    /// you looked, what it holds, its activity. Read through the Wallet's
    /// pick (`walletScope` is its address); never your money.
    case followedWallet

    // ── Your account's doors ─────────────────────────────────────────────────
    /// The monthly recovery check.
    case recoveryKey
    /// Your own node per network.
    case nodes

    // ── Holdings' doors ──────────────────────────────────────────────────────
    /// Lending, perps, liquidity, stakes and orders.
    case positions
    /// The apps that made you a wallet.
    case apps
    case nfts

    // ── Spending's doors ─────────────────────────────────────────────────────
    /// What renews, and what it costs.
    case subscriptions
    case places
    case fees
    /// What your account's round-ups bought, never in the total.
    case roundUps
    /// What your money earned, by month and place, never in the total.
    case earned

    var id: String { rawValue }

    /// The tiles, in the publication's order: the ones that are never empty
    /// first, so the strip's head is the same on every wallet. They
    /// draw in this order, not A–Z. `allCases` adds the pages.
    /// **ONE TILE, SO NONE.** Home is the Wallet's only place;
    /// Holdings, Activity and Spending are pages reached from Home's cards
    /// and from Activity's Money, each with Home behind its title.
    static let order: [WalletSection] = [.home]

    /// Home's doors, in the row's order (Markets left for
    /// its tile).
    static let homeDoors: [WalletSection] = [.yourAccount, .following, .needsYou,
                                             .permissions, .threats]
    /// The pages Home's holdings card leads to: each goes back to Home.
    static let holdingsDoors: [WalletSection] = [.apps, .positions, .nfts]
    /// Spending's doors (Round-ups).
    static let spendingDoors: [WalletSection] = [.subscriptions, .places, .fees, .roundUps, .earned]
    /// Your account's doors: the recovery key's check.
    static let yourAccountDoors: [WalletSection] = [.recoveryKey, .nodes]

    /// The page a page was opened from, where its title goes back: nil for a
    /// tile.
    var parent: WalletSection? {
        if Self.order.contains(self) { return nil }
        if Self.spendingDoors.contains(self) { return .spending }
        if Self.yourAccountDoors.contains(self) { return .yourAccount }
        if self == .watchedToken { return .watchlist }
        if self == .followedWallet { return .following }
        return .home
    }

    var isTile: Bool { parent == nil }

    /// Which scopes can be EMPTY: each must carry an `emptyBody`.
    var isConditional: Bool {
        switch self {
        case .home: return false
        default: return true
        }
    }

    /// `home` is the only scope that is always available.
    var isAlwaysPresent: Bool { self == .home }

    var label: String {
        switch self {
        case .home:            return String(localized: "Home")
        // Wallet, the word Activity names it by (amending an earlier
        // ruling; ruled twice the same day): "Money" since then
        // stood under Activity's "Wallet".
        // **ACTIVITY, THE WORD ITS DOOR SAYS (user, 2026-11-29: "on
        // home it's listed as Activity, but when you open it the title is
        // Wallet. probably they should be the same").** The Mac's rail names
        // the Feed Activity, so the Mac keeps Wallet.
        // **TRANSACTIONS (2026-12-07):** Home's door to it became the
        // Transactions line of the Activity group (2026-12-06), so the page
        // takes the door's word, the rule kept.
        case .activity:
            #if targetEnvironment(macCatalyst)
            return String(localized: "Wallet")
            #else
            return String(localized: "Transactions")
            #endif
        // A statement of the month (2026-12-06, was Spending).
        case .spending:        return String(localized: "Statement")
        // **SETTINGS (owner, 2026-12-17: "we could call accounts settings
        // instead and that makes it more conceptually familiar"), was
        // Accounts.** The page always held your accounts, Security, Saving
        // and the app; on Home it is a mark beside Public.
        case .yourAccount:     return String(localized: "Settings")
        case .following:       return String(localized: "Following")
        case .needsYou:        return String(localized: "Needs you")
        case .permissions:     return String(localized: "Permissions")
        case .threats:         return String(localized: "Risks")
        case .watchlist:       return String(localized: "Watchlist")
        // The title names the token itself (`FeedScreen+RoomTitle`).
        case .watchedToken:    return String(localized: "Token")
        // The title names the wallet itself (`FeedScreen+RoomTitle`).
        case .followedWallet:  return String(localized: "Account")
        case .positions:       return String(localized: "Positions")
        // "Linked", never "Accounts" (user, 2026-12-07): Home drew both
        // while Settings was named Accounts. What a bank, an exchange or
        // an app holds for you, linked to Casberi.
        case .apps:            return String(localized: "Linked")
        case .nfts:            return String(localized: "NFTs")
        case .subscriptions:   return String(localized: "Subscriptions")
        // "Places" did not say whether a subscription counted (user,
        // 2026-11-14): this is the spend that is not one. "Everything
        // else" is past the 13 characters a label gets, and its page's
        // title would cut off.
        case .places:          return String(localized: "Places")
        case .fees:            return String(localized: "Fees")
        case .roundUps:        return String(localized: "Round-ups")
        case .earned:          return String(localized: "Earned")
        case .recoveryKey:     return String(localized: "Recovery key")
        case .nodes:           return String(localized: "Nodes")
        }
    }

    /// Statement's places: "Places", beside Subscriptions or alone (the
    /// canvas, 2026-12-07, retiring #609's "The rest"). The door, its
    /// page's title and its card read this one name.
    static func placesLabel(alone: Bool) -> String {
        WalletSection.places.label
    }

    /// What a scope holds, for the accessibility label and the tooltip.
    var summary: String {
        switch self {
        case .home:            return String(localized: "The balance, and what needs you")
        case .activity:        return String(localized: "Every transaction, by day")
        case .spending:        return String(localized: "What left your accounts, by place")
        case .yourAccount:     return String(localized: "Your account's keys and round-ups")
        case .following:       return String(localized: "The accounts and apps you follow")
        case .needsYou:        return String(localized: "What is waiting on you")
        case .permissions:     return String(localized: "Who can spend from you")
        case .threats:         return String(localized: "Address poisoning, fake tokens and fake transfers")
        case .watchlist:       return String(localized: "The tokens you watch")
        case .watchedToken:    return String(localized: "A token you watch")
        case .followedWallet:  return String(localized: "A wallet you follow")
        case .positions:       return String(localized: "Money lent, pooled, staked or held as a perp")
        case .apps:            return String(localized: "What each account holds for you")
        case .nfts:            return String(localized: "Your collections")
        case .subscriptions:   return String(localized: "What renews, and what it costs you")
        case .places:          return String(localized: "Where your money went")
        case .fees:            return String(localized: "What your sends paid the network")
        case .roundUps:        return String(localized: "What your round-ups bought")
        case .earned:          return String(localized: "What your money earned, by month")
        case .recoveryKey:     return String(localized: "Whether your recovery key still works")
        case .nodes:           return String(localized: "Where your account reads each network")
        }
    }

    /// Which scopes the strip offers: **every tile, on every wallet.**
    static func present() -> [WalletSection] { order }

    /// The pages a door may open: the tiles, and every page behind a door.
    static func pages(tiles: [WalletSection]) -> [WalletSection] {
        tiles + allCases.filter { !tiles.contains($0) && !$0.isTile }
    }

    /// **THE SHORT STATE, drawn where the scope's headline would go.**
    var emptyHeadline: String? {
        switch self {
        case .home:            return String(localized: "No balance yet")
        case .activity:        return String(localized: "Nothing yet")
        case .spending:        return String(localized: "Nothing spent")
        case .yourAccount:     return String(localized: "No account yet")
        case .following:       return String(localized: "Nothing followed")
        case .needsYou:        return String(localized: "Nothing waiting")
        case .permissions:     return String(localized: "No permissions")
        case .threats:         return String(localized: "No risks")
        case .watchlist:       return String(localized: "Nothing watched")
        case .watchedToken:    return String(localized: "No price yet")
        case .followedWallet:  return String(localized: "Nothing read yet")
        case .positions:       return String(localized: "No positions")
        case .apps:            return String(localized: "No accounts")
        case .nfts:            return String(localized: "No collections")
        case .subscriptions:   return String(localized: "No subscriptions yet")
        case .places:          return String(localized: "Nothing else")
        case .fees:            return String(localized: "No fees")
        case .roundUps:        return String(localized: "No round-ups")
        case .earned:          return String(localized: "Nothing earned yet")
        case .recoveryKey:     return String(localized: "Not checked yet")
        case .nodes:           return OwnNode.publicWord
        }
    }

    /// **THE CLAUSE THE HEADLINE AND THE DRAWING CANNOT SAY.**
    /// VoiceOver's value: what the scope holds, with the bound on the read.
    var emptyBody: String? {
        switch self {
        case .home:
            // What was found, never why nothing was.
            return String(localized: "What these accounts are worth, and the line it traces.")
        case .activity:
            return String(localized: "Every send, receipt, swap and charge, by day.")
        case .spending:
            // What counts, and what is left out.
            return String(localized: "Card and wallet spending by week or month, without your own moves or swaps.")
        case .yourAccount:
            return String(localized: "The account Casberi makes you, its keys and its round-ups.")
        case .following:
            return String(localized: "Wallets you watch and apps you connected.")
        case .needsYou:
            return String(localized: "Signatures, transfers, keys, renewals and bills due.")
        case .permissions:
            return String(localized: "A delegate or a token approval that can spend from you.")
        case .threats:
            return String(localized: "Lookalike addresses, fake tokens, fake transfers.")
        case .watchlist:
            return String(localized: "Tokens you keep an eye on, priced, with the day's change.")
        case .watchedToken:
            return String(localized: "Its price, the day's change and its chart.")
        case .followedWallet:
            return String(localized: "What it did since you looked, what it holds, and its moves.")
        case .positions:
            return String(localized: "Money lent, pooled, staked or held as a perp.")
        case .apps:
            return String(localized: "Banks, exchanges and apps, largest first.")
        case .nfts:
            return String(localized: "The collections you chose to show.")
        case .subscriptions:
            return String(localized: "Repeating bills on cards and accounts, plus yours.")
        case .places:
            return String(localized: "Every place you paid this window, largest first.")
        case .fees:
            return String(localized: "Gas on every transaction your wallets sent, by network.")
        case .roundUps:
            return String(localized: "Your round-ups and what they bought, outside the total.")
        case .earned:
            return String(localized: "Interest, rewards and fees, by month and by place.")
        case .recoveryKey:
            return String(localized: "Recovery key, checked monthly with Face ID. No fee.")
        case .nodes:
            return String(localized: "Public nodes over Tor, or your own node.")
        }
    }

    /// Resolve the scope actually shown from the one the person last picked.
    ///
    /// **Falls back to `.home`, never to "the first present scope."** A
    /// remembered scope the room no longer has — Security since removed — fails
    /// its raw value and resolves to Home rather than to an empty page.
    static func resolve(_ wanted: WalletSection?, present: [WalletSection]) -> WalletSection {
        guard let wanted, present.contains(wanted) else { return .home }
        return wanted
    }

    /// Whether the strip is worth drawing at all: one scope is a label, not a
    /// control.
    static func shows(present: [WalletSection]) -> Bool { present.count > 1 }
}
