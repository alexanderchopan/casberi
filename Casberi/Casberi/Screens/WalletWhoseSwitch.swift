import SwiftUI

/// What is left of the Yours, Following, All choice: whose account is yours,
/// which wallets you follow, and letting go of a scope an older build
/// remembered. Nothing draws the choice: Home is your money, and the wallets
/// you follow are Home's Following row.
enum WalletWhoseSwitch {
    /// Your Casberi account, when the Wallet holds it: creating or recovering
    /// it watches it (`MoveScreen`), and Yours narrows to a watched account,
    /// so an unwatched one would be an empty box with nothing to say why.
    static var yours: String? {
        guard let own = YourAccountDemo.shownAddress else { return nil }
        // The demo's account is in the demo's holdings without a watch.
        if YourAccountDemo.isOn { return own }
        guard WalletStore.shared.addresses.contains(where: { WalletWatch.sameAddress($0.address, own) })
        else { return nil }
        return own
    }

    /// The wallets Following stands for: every watched address but yours.
    static var followed: [String] {
        let own = YourAccountDemo.shownAddress
        return WalletStore.shared.addresses.map(\.address)
            .filter { a in own.map { !WalletWatch.sameAddress(a, $0) } ?? true }
    }

    /// Unfollowing the last wallet clears a scope left on one of them, so
    /// Home is never narrowed to a wallet that is gone. An app's pick stays:
    /// its menu is its own way back.
    @MainActor static func settleUnfollowed(_ chrome: ShellChrome) {
        guard let scope = chrome.walletScope, !RoomAccounts.isSeat(scope) else { return }
        chrome.walletScope = nil
    }

    /// Where a launch opens the Wallet: yours unless you
    /// last chose Everything. Once per launch, and never over a pick
    /// something else already made.
    @MainActor private static var applied = false
    @MainActor static func applyLaunchChoice(_ chrome: ShellChrome) {
        guard !applied else { return }
        applied = true
        chrome.walletScope = rememberedScope(over: chrome.walletScope)
    }

    /// The scope the remembered choice names, unless `current` already
    /// holds a pick.
    /// With no switch the Wallet opens on your money: a
    /// remembered Yours or Following is let go, an app's pick kept.
    @MainActor private static func rememberedScope(over current: String?) -> String? {
        guard let current else { return nil }
        if WalletWhose.isFollowing(current) { return nil }
        if let yours, WalletWatch.sameAddress(current, yours) { return nil }
        return current
    }

    /// **HOME SHOWS THE CHOICE YOU MADE ON HOLDINGS.** Back on
    /// the phone's Home from a Wallet page, the card reads the remembered
    /// Yours · Following · All, whatever the page left: a way back cleared
    /// the scope (seen: Home went from Yours to All by opening Account and
    /// swiping back), and one wallet's or one app's pick is that page's.
    @MainActor static func settleHome(_ chrome: ShellChrome) {
        let scope = rememberedScope(over: nil)
        if chrome.walletScope != scope { chrome.walletScope = scope }
    }
}
