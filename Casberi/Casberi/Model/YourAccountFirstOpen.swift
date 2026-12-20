import UIKit

/// **YOUR ACCOUNT IS MADE WHEN YOU FIRST OPEN THE WALLET (prd §1741, user:
/// "we could also create account automatically for the user"; of the walk:
/// "behind the door is good").** A new person opened the Wallet onto a page
/// with nothing in it and a verb, and had to walk four steps before owning
/// an address. Now the first open of an EMPTY Wallet makes the account, as
/// `MoveScreen.create` does (`YourAccountKey.create` reaches no network, so
/// the account can receive at once and exists on chain at its first send),
/// and Home's door says "Finish setup" until the walk has been taken.
///
/// **Only on a Wallet with nothing in it, and once.** Someone who already
/// follows an account and never made their own chose that, so their door
/// stays "Create an account". An account waiting in iCloud Keychain to be
/// brought back is theirs to bring: nothing is made over it. And a phone
/// that cannot make the key (no passcode) is asked once, not at every open;
/// the door's verb still makes one by hand.
@MainActor
enum YourAccountFirstOpen {
    private static let triedKey = "yourAccount.firstOpen.tried.v1"
    private static func pendingKey(_ account: String) -> String {
        "yourAccount.firstOpen.setupPending." + account.lowercased()
    }

    private static func madeKey(_ account: String) -> String {
        "yourAccount.firstOpen.made." + account.lowercased()
    }

    /// The account was made on this install, so nothing was in it before:
    /// Home may say $0 while its first read is still out (prd §2027). An
    /// account brought back from iCloud Keychain is not, and waits to be read.
    static func madeHere(_ account: String) -> Bool {
        UserDefaults.standard.bool(forKey: madeKey(account))
    }

    private static let savedKey = "yourAccount.firstOpen.savedElsewhere"
    /// A recovery is saved for an account this phone cannot bring back by
    /// itself, so Home's door says Restore, not Create.
    static var savedElsewhere: Bool { UserDefaults.standard.bool(forKey: savedKey) }

    /// This phone's own record and keys outlive a reinstall: the account
    /// simply comes back, the same one, asking nothing.
    private static func takeBack() -> Bool {
        guard !DemoMode.isActive, YourAccountKey.address == nil,
              UIApplication.shared.isProtectedDataAvailable, YourAccountKey.holdsRecord,
              let back = try? YourAccountKey.create() else { return false }
        WalletStore.shared.add(back, label: WalletStore.yourAccountName)
        return true
    }

    /// Make the account for anyone who has none (owner, 2026-12-20: "the user
    /// shouldn't be able to land on this screen without an account"): following
    /// or adding wallets no longer leaves Home asking for one. Never over one
    /// that may be yours already (a saved recovery, or a wallet standing under
    /// your account's name while its key is still on the way). Once it has
    /// made one it never makes another, so removing it holds.
    /// Returns the address made, nil when nothing was.
    @discardableResult
    static func makeIfFresh() -> String? {
        if takeBack() { return nil }
        guard !DemoMode.isActive,
              YourAccountKey.address == nil,
              !WalletStore.shared.addresses.contains(where: { $0.label == WalletStore.yourAccountName }),
              !UserDefaults.standard.bool(forKey: triedKey),
              // Before the first unlock nothing saved can be read, so an
              // empty read proves nothing (prd §1361).
              UIApplication.shared.isProtectedDataAvailable
        else { return nil }
        let saved = !YourAccountRecovery.accounts().isEmpty
        UserDefaults.standard.set(saved, forKey: savedKey)
        guard !saved else { return nil }
        // Round-ups start on only for someone with nothing here yet: it must
        // never switch on under a wallet already in use.
        let empty = WalletStore.shared.addresses.isEmpty
        do {
            let made = try YourAccountKey.create()
            // Marked once made, so a Keychain that refused is asked again.
            UserDefaults.standard.set(true, forKey: triedKey)
            // Followed in the Wallet from the start, as a made account is.
            WalletStore.shared.add(made, label: WalletStore.yourAccountName)
            UserDefaults.standard.set(true, forKey: pendingKey(made))
            UserDefaults.standard.set(true, forKey: madeKey(made))
            // **BACKED UP WITHOUT ASKING (prd §2027, user: "is there a way to
            // make the backup to keychain happen automatically w/o them
            // choosing").** The recovery key is free and asks nothing of the
            // person, so an account made for them is made recoverable; the
            // walk's recovery page is skipped for it. A Keychain that
            // refuses leaves the page and the nudge to ask, as before.
            // **ROUND-UPS START ON, AT $1 (prd §2027, user: "we can make
            // roundups be automatic").** The walk's last page says so and
            // where to turn it off; nothing moves until the first send.
            if empty, !RoundUps.setting.on { RoundUps.setting = RoundUps.Setting(on: true).simple }
            if (try? YourAccountRecovery.make(for: made)) != nil {
                var choice = YourAccountSetup.choice(for: made) ?? YourAccountSetup.Choice()
                choice.recovery = true
                YourAccountSetup.save(choice, for: made)
            }
            #if DEBUG
            NSLog("yourAccountFirstOpen| made %@", AddressTail.short(made))
            #endif
            return made
        } catch {
            #if DEBUG
            NSLog("yourAccountFirstOpen| failed: %@", String(describing: error))
            #endif
            return nil
        }
    }

    /// The walk has not been taken for an account made here: Home's door
    /// says "Finish setup" and opens the walk.
    static func setupPending(_ account: String) -> Bool {
        UserDefaults.standard.bool(forKey: pendingKey(account))
    }

    /// The walk ended, on Done or on Receive, or was put away unfinished
    /// (prd §1741b): the door is Your account again, and its word says what
    /// is still missing.
    static func walked(_ account: String) {
        UserDefaults.standard.removeObject(forKey: pendingKey(account))
    }
}
