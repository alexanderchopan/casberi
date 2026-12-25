import SwiftUI
import SwiftData

// The wallet's tiles section and the readings it draws from, split out of
// FeedScreen.swift. Nothing here changed but the file it lives
// in and, where another file reads a member, its access level.
extension FeedScreen {
    /// The wallet this room is scoped to (widened to the category) — nil is
    /// "All". Scopes the balance lede, holdings treemap, NFT strip and the
    /// rows to one watched wallet.
    ///
    /// **A window onto `ShellChrome.walletScope`, not `@State`, and that is
    /// the whole point of the category-wide scope.** It used to be `@State` here, which made it a
    /// property of ONE room: `MainSurface` gives its single `FeedScreen` an
    /// `.id(filter.source)`, so moving to Peer destroys this screen and every
    /// bit of its state — which is why the scope silently evaporated on a room
    /// change and why no wallet room but the balance room could be narrowed at
    /// all. Held on the shell, one scope now spans the whole category.
    ///
    /// **An ADDRESS only.** The menu also picks an app the Wallet
    /// folded in (`RoomAccounts`), scoped as `seat:<name>`; every reader of
    /// this property means an address, so a seat reads as nil here and as
    /// `selectedSeat` below.
    var selectedWallet: String? {
        get { RoomAccounts.isSeat(chrome.walletScope) || WalletWhose.isFollowing(chrome.walletScope) ? nil : chrome.walletScope }
        nonmutating set { chrome.walletScope = newValue }
    }

    /// Following lit as a group: every wallet you follow at once,
    /// read as neither an address nor an app.
    var walletOnFollowing: Bool { WalletWhose.isFollowing(chrome.walletScope) }

    /// The wallets Following stands for, when it is lit; nil otherwise.
    /// The Wallet holds your own account and nothing else, and no read is
    /// on its way: the new person's Home.
    var walletOnlyYourEmptyAccount: Bool {
        guard let own = YourAccountDemo.shownAddress, holdingsReads == 0, !walletOnFollowing else { return false }
        return WalletStore.shared.addresses.allSatisfy { WalletWatch.sameAddress($0.address, own) }
    }

    var walletFollowingOnly: [String]? { walletOnFollowing ? WalletWhoseSwitch.followed : nil }

    /// **ALL IS YOUR MONEY:** with nothing picked, the wallets
    /// you follow are left out — your account's line, never theirs. Nil
    /// while you follow nobody (nothing to leave out).
    var walletOwnOnly: [String]? {
        guard walletOnAll else { return nil }
        let followed = FollowedNews.followed
        guard !followed.isEmpty else { return nil }
        return wallet.addresses.map(\.address).filter { a in !followed.contains { WalletWatch.sameAddress($0, a) } }
    }

    /// The wallets All leaves out: every one you follow.
    var walletExcluded: [String]? {
        guard walletOnAll else { return nil }
        let followed = FollowedNews.followed
        return followed.isEmpty ? nil : followed
    }

    /// All: no account, app or group picked.
    var walletOnAll: Bool { chrome.walletScope == nil }

    /// The app the menu picked, when it picked an app rather than an address.
    ///
    /// Nil once the app is disconnected: a pick that is no longer in the menu
    /// reads as All, as an unwatched address does (`onChange(of: wallet.addresses)`).
    var selectedSeat: RoomAccounts.Seat? {
        // An app with no pick is never a scope, whatever a stored
        // pick or a launch hook names.
        guard let seat = RoomAccounts.seat(chrome.roomScope(source), in: source), seat.picks,
              RoomAccounts.isConnected(seat, names: connectedSeatNames) else { return nil }
        return seat
    }

    /// The portfolio the box and Holdings state: the whole read, or the picked
    /// app's slice of it. Sliced HERE as well as when the read
    /// lands, because a read that landed before the pick would otherwise put
    /// the whole Wallet's total under one app's name (measured: "$44K" over
    /// a card app, which holds nothing in the total). `scoped` is idempotent.
    var portfolioShown: WalletPortfolio? {
        guard let whole = portfolioUnhidden?.hiding(walletHidden), !whole.isEmpty else { return nil }
        return whole
    }

    /// The same, with the tokens you hid still in: what Holdings' Hidden row
    /// counts and brings back.
    var portfolioUnhidden: WalletPortfolio? {
        // **NEVER ANOTHER ACCOUNT'S TOTAL.** Read for a scope
        // since left, it waits for this scope's own read rather than stand
        // under the new account's name.
        guard portfolio == nil || portfolioScope == chrome.walletScope else { return nil }
        guard let seat = selectedSeat else { return portfolio }
        guard let slice = portfolio.map({ Self.slice($0, for: seat) }), !slice.isEmpty else { return nil }
        return slice
    }

    /// Hide or show a token, and repaint the map the read painted (it is a
    /// document drawn once per read) over what is now shown.
    func walletSetHidden(_ target: HiddenTokens.Target, hidden: Bool) {
        HiddenTokens.set(target, hidden: hidden)
        DSHaptic.selection()
        withAnimation(DS.Motion.standard) {
            walletHidden = HiddenTokens.current
            if let shown = portfolioShown { blockStream.paint(walletMapDoc(shown)) }
            else if portfolio != nil { blockStream.paint([]) }
        }
    }

    /// Whether an app the menu picked records a balance line of its own:
    /// Privy, whose store notes its shown total per read. Every
    /// other app's money is read with no history, so it draws no line.
    func seatKeepsLine(_ seat: RoomAccounts.Seat) -> Bool {
        seat.source == PrivyHomeFeed.source
    }

    func seatValueSamples(_ seat: RoomAccounts.Seat) -> [WalletStore.ValueSample] {
        seatKeepsLine(seat) ? PrivyHomeStore.shared.valueSamples : []
    }

    /// An app's share of the Wallet's money. Safe is no pick: a
    /// Safe's money is its address's, picked as any account is.
    static func slice(_ whole: WalletPortfolio, for seat: RoomAccounts.Seat) -> WalletPortfolio {
        whole.scoped(to: seat)
    }

    /// The catalogue names of every connected or attention-needing seat.
    var connectedSeatNames: Set<String> {
        Set(bridges.bridges.filter { $0.status != .paused }.map(\.name))
    }

    /// The portfolio's own value-history line (2026-07-18), leading the
    /// treemap — real samples off `WalletStore.combinedValueSamples()`
    /// (recorded on every real holdings fetch since a wallet was watched, not
    /// synthesized). Empty (no section) until two aligned samples exist.
    /// How many transactions the feed previews before handing off to the
    /// history page (2026-07-20). Five is the count that still reads as "here's
    /// what's new" rather than a log — the reads above it are the point of this
    /// screen, and an unbounded stream buried all four of them.
    static let walletPreviewRows = 5

    /// The record the box's line is drawn from: an app's, an address's, or
    /// the combined line.
    var walletBoxSamples: [WalletStore.ValueSample] {
        selectedSeat.map(seatValueSamples)
            ?? selectedWallet.map { wallet.valueSamples(forAddress: $0) }
                ?? wallet.combinedValueSamples(only: walletFollowingOnly ?? walletOwnOnly)
    }

}
