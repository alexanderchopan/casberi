import Foundation

/// The wallet room's SCOPE — which of its pages is on screen (prd §483).
///
/// **FIVE TILES, EVERY LIST BEHIND A DOOR (prd §1480, user: "i want to totally
/// refactor wallet. it has the right things, but has redundancy, shows too
/// much"; Markets deleted by §1529).** The tiles are Home · Holdings ·
/// Activity · Spending, and each answers one question:
///
///   • **Home** is the overview: the balance and its line, then five doors —
///     Your account, Following, Needs you, Permissions, Threats.
///   • **Activity** is the stream: every transaction by day.
///   • **Holdings** is what the money is: Accounts, Tokens, Positions, Apps,
///     NFTs, each a door.
///   • **Spending** is a reading of Activity: Subscriptions, Places, Fees,
///     Round-ups (§1523).
///
/// Security is deleted (user: "we will break those out into what they are"):
/// your account's controls are Your account's, approvals and delegations are
/// Permissions, the three kinds of flagged transfer are Threats, and a Safe
/// signature waiting on you is a Needs you row.
///
/// **A PAGE IS A SCOPE WITH NO TILE.** Subscriptions was the first (§1232);
/// every door opens one. A page names the page it opened from (`parent`), and
/// its title's category word goes back there (prd §1480 item 9).
///
/// **ORDER is the publication's, and the tiles DRAW it (prd §1686, amending
/// §995 for the Wallet: `keepsOrder`)**: Home · Holdings · Activity ·
/// Spending. The self-test pins both.
///
/// Foundation-only by design: `scripts/wallet-section-selftest.sh` compiles it
/// WHOLE and unmodified.
enum WalletSection: String, CaseIterable, Identifiable, Sendable {
    // ── The tiles ────────────────────────────────────────────────────────────
    case home
    /// Every transaction by day, pending first (prd §1480 item 3).
    case activity
    /// A reading of Activity: subscriptions, places, fees (prd §1468, §1480).
    case spending

    // ── Home's doors ─────────────────────────────────────────────────────────
    /// The account the app made you, and its controls (prd §1480 item 6).
    case yourAccount
    /// Every other account the Wallet reads, where you add, rename and remove.
    case following
    /// Every ask, from every page.
    case needsYou
    /// Approvals and delegations: who can spend from you.
    case permissions
    /// Address poisoning, fake tokens, fake transfers.
    case threats
    /// The tokens you watch, open on Home and all of them here (prd §1632).
    case watchlist
    /// One watched token: its price, its chart, what you hold of it.
    case watchedToken
    /// One wallet you follow, on its own page (prd §1969): what it did since
    /// you looked, what it holds, its activity. Read through the Wallet's
    /// pick (`walletScope` is its address); never your money.
    case followedWallet

    // ── Your account's doors ─────────────────────────────────────────────────
    /// The monthly recovery check (prd §1509 item 4, §1515).
    case recoveryKey
    /// Your own node per network (prd §1509 item 5, §1517).
    case nodes

    // ── Settings' pages (money only, 2026-12-19) ────────────────────────────
    /// Your accounts, Security, Saving, Privacy and App, each a bubble on
    /// Settings that opens its own page.
    case settingsAccounts, settingsSecurity, settingsSaving, settingsPrivacy, settingsApp

    // ── Holdings' doors ──────────────────────────────────────────────────────
    /// Lending, perps, liquidity, stakes and orders (prd §1107).
    case positions
    /// The apps that made you a wallet (prd §1124).
    case apps
    case nfts

    // ── Spending's doors ─────────────────────────────────────────────────────
    /// What renews, and what it costs (prd §1111).
    case subscriptions
    case places
    case fees
    /// What your account's round-ups bought, never in the total (prd §1523).
    case roundUps

    var id: String { rawValue }

    /// The tiles, in the publication's order: the ones that are never empty
    /// first (§483), so the strip's head is the same on every wallet. They
    /// draw in this order, not A–Z (prd §1686). `allCases` adds the pages.
    /// **ONE TILE, SO NONE (prd §1807).** Home is the Wallet's only place;
    /// Holdings, Activity and Spending are pages reached from Home's cards
    /// and from Activity's Money, each with Home behind its title.
    static let order: [WalletSection] = [.home]

    /// Home's doors, in the row's order (prd §1480 item 2; Markets left for
    /// its tile, §1498).
    static let homeDoors: [WalletSection] = [.yourAccount, .following, .needsYou,
                                             .permissions, .threats]
    /// The pages Home's holdings card leads to: each goes back to Home.
    static let holdingsDoors: [WalletSection] = [.apps, .positions, .nfts]
    /// Spending's doors (prd §1480 item 5; Round-ups, §1523).
    static let spendingDoors: [WalletSection] = [.subscriptions, .places, .fees, .roundUps]
    /// Your account's doors (prd §1515): the recovery key's check.
    static let yourAccountDoors: [WalletSection] = [.recoveryKey, .nodes, .settingsAccounts,
                                                   .settingsSecurity, .settingsSaving,
                                                   .settingsPrivacy, .settingsApp]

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
        // Wallet, the word Activity names it by (prd §1828, amending §1812
        // item 5; ruled twice the same day, also §1832): "Money" since §1808
        // stood under Activity's "Wallet".
        // **ACTIVITY, THE WORD ITS DOOR SAYS (prd §2025, user, 2026-11-29: "on
        // home it's listed as Activity, but when you open it the title is
        // Wallet. probably they should be the same").** The Mac's rail names
        // the Feed Activity, so the Mac keeps Wallet.
        // **TRANSACTIONS (2026-12-07):** Home's door to it became the
        // Transactions line of the Activity group (2026-12-06), so the page
        // takes the door's word, §2025's rule kept.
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
        case .recoveryKey:     return String(localized: "Recovery key")
        case .nodes:           return String(localized: "Nodes")
        case .settingsAccounts: return String(localized: "Your accounts")
        case .settingsSecurity: return String(localized: "Security")
        case .settingsSaving:  return String(localized: "Savings")
        case .settingsPrivacy: return String(localized: "Privacy")
        case .settingsApp:     return String(localized: "App")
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
        case .yourAccount:     return String(localized: "Your account's keys, limit and round-ups")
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
        case .recoveryKey:     return String(localized: "Whether your recovery key still works")
        case .nodes:           return String(localized: "Where your account reads each network")
        case .settingsAccounts: return String(localized: "Your accounts and their addresses")
        case .settingsSecurity: return String(localized: "Your keys and backup")
        case .settingsSaving:  return String(localized: "Round-ups and your goal")
        case .settingsPrivacy: return String(localized: "How you are seen")
        case .settingsApp:     return String(localized: "Theme, language and support")
        }
    }

    /// Which scopes the strip offers: **every tile, on every wallet (prd §611).**
    static func present() -> [WalletSection] { order }

    /// The pages a door may open: the tiles, and every page behind a door.
    static func pages(tiles: [WalletSection]) -> [WalletSection] {
        tiles + allCases.filter { !tiles.contains($0) && !$0.isTile }
    }

    /// **THE SHORT STATE, drawn where the scope's headline would go (prd §611).**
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
        case .recoveryKey:     return String(localized: "Not checked yet")
        case .nodes:           return OwnNode.publicWord
        case .settingsAccounts: return String(localized: "No accounts yet")
        case .settingsSecurity: return String(localized: "No keys yet")
        case .settingsSaving:  return String(localized: "Nothing to save from yet")
        case .settingsPrivacy: return String(localized: "Nothing set yet")
        case .settingsApp:     return String(localized: "Nothing to change")
        }
    }

    /// **THE CLAUSE THE HEADLINE AND THE DRAWING CANNOT SAY (prd §799).**
    /// VoiceOver's value: what the scope holds, with the bound on the read.
    var emptyBody: String? {
        switch self {
        case .home:
            // What was found, never why nothing was (§83).
            return String(localized: "What these accounts are worth, and the line it traces.")
        case .activity:
            return String(localized: "Every send, receipt, swap and charge, by day.")
        case .spending:
            // What counts, and what is left out (§1201).
            return String(localized: "What your cards and wallets paid to places this week or month, against the last one; a move of your own or a swap never counts.")
        case .yourAccount:
            return String(localized: "The account Casberi makes you, its keys, its spend limit and its round-ups.")
        case .following:
            return String(localized: "Wallets you watch and apps you connected.")
        case .needsYou:
            return String(localized: "A signature, a transfer, a key, a renewal or a bill waiting on you.")
        case .permissions:
            return String(localized: "A delegate or a token approval that can spend from you.")
        case .threats:
            return String(localized: "An address made to look like yours, a fake token or a fake transfer.")
        case .watchlist:
            return String(localized: "Tokens you keep an eye on, priced, with the day's change.")
        case .watchedToken:
            return String(localized: "Its price, the day's change and its chart.")
        case .followedWallet:
            return String(localized: "What it did since you looked, what it holds, and its moves.")
        case .positions:
            return String(localized: "Money lent, pooled, staked or held as a perp.")
        case .apps:
            return String(localized: "Banks, exchanges and apps: what each holds for you, largest first.")
        case .nfts:
            return String(localized: "The collections you chose to show.")
        case .subscriptions:
            return String(localized: "Plans that renew on a card or account, the bills that repeat, and the ones you add.")
        case .places:
            return String(localized: "Every place you paid this window, largest first.")
        case .fees:
            return String(localized: "Gas on every transaction your wallets sent, by network.")
        case .roundUps:
            return String(localized: "The change your sends rounded up, and the token it bought; never part of the total.")
        case .recoveryKey:
            return String(localized: "Your recovery key, checked once a month with Face ID: no fee, nothing sent.")
        case .nodes:
            return String(localized: "Each network read from its public nodes through Tor, or from a node of your own.")
        case .settingsAccounts:
            return String(localized: "Make an account in Move and its addresses stand here.")
        case .settingsSecurity:
            return String(localized: "Make an account in Move and its keys and backup stand here.")
        case .settingsSaving:
            return String(localized: "Make an account in Move to round up what you spend.")
        case .settingsPrivacy:
            return String(localized: "Tor, your nodes and hidden balances are set here.")
        case .settingsApp:
            return String(localized: "The theme, the language and support are set here.")
        }
    }

    /// Resolve the scope actually shown from the one the person last picked.
    ///
    /// **Falls back to `.home`, never to "the first present scope."** A
    /// remembered scope the room no longer has — Security since §1480 — fails
    /// its raw value and resolves to Home rather than to an empty page.
    static func resolve(_ wanted: WalletSection?, present: [WalletSection]) -> WalletSection {
        guard let wanted, present.contains(wanted) else { return .home }
        return wanted
    }

    /// Whether the strip is worth drawing at all: one scope is a label, not a
    /// control (§83).
    static func shows(present: [WalletSection]) -> Bool { present.count > 1 }
}
