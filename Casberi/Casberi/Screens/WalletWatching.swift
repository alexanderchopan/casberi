import SwiftUI
import SwiftData

/// THE WATCHED FIVE, AFTER THE PINNED SECTION (2026-08-29).
///
/// **What this file replaces.** `WalletRosterSection` drew the five addresses
/// this app reads as a block above the address book — one change lifted it out of
/// `WalletScreen`, a later one moved it into the book, and 2026-08-27 flattened its
/// raised card because "the screen read as a wallet widget with an address book
/// underneath rather than as an address book". A later change finishes that same move by
/// deleting the block: the five are ordinary rows in the A–Z list now, found
/// through the `Watching` chip, and this file is the two things the block was
/// doing that a row cannot do for itself.
///
/// **Why the block had to go**, in the user's own words: *"if a user can only
/// watch five addresses, why do we even have a watched section in the address
/// book … those addresses can just be in the address book like the rest are and
/// a user can filter."* Three facts back it. The five ALREADY have a permanent
/// home — the face scope rail above every feed — so the block was the third
/// surface for one set. The block made the book two lists, which is the shape
/// the ownership boundary exists to prevent and which it accidentally rebuilt one level down. And
/// the bug that started this session was a pure consequence of the split:
/// unwatching DEMOTED a row from the top block into the list below, silently,
/// which is indistinguishable from a delete that failed — so you removed twice,
/// with the same word, to get rid of one address.
///
/// **The ownership boundary survives it.** Its ruling is that watching is not an attribute any
/// screen showing people can toggle, and a filter is a property of the LIST
/// while a star is a control on the ROW. No star returns; `AddressBookRow`'s
/// `onToggleWatch` is still passed by nobody, and the harness still says so.

/// Stopping a watch, in ONE place.
///
/// It has two call sites — the book row's swipe and menu, and the address
/// card's overflow menu — and it must never have two implementations, because
/// it does three things a second copy would get subtly differently: it prunes
/// the wallet's landed rows out of the corpus, it decides whether the BOOK
/// entry leaves with the watch, and it owes the person a sentence and an undo
/// for both.
@MainActor
enum WalletUnwatch {

    /// Stop reading an address, and say what happened to it.
    ///
    /// **The fold** (`AddressBookShape.unwatchKeepsEntry`). `WalletStore.add`
    /// files EVERY watched wallet in the book, and for a bare pasted address it
    /// files it under a placeholder it minted itself — so for that wallet the
    /// book entry is not a second fact, it is the residue of the watch. The
    /// residue leaves with it; anything somebody authored stays.
    ///
    /// **The sentence.** Under the merged list an unwatch no longer moves
    /// the row anywhere, which removes the demotion this toast originally
    /// existed to explain — but it still deletes landed rows, and in the folded
    /// case it deletes the entry too, so a destructive act with no report and no
    /// way back is not one this app performs.
    ///
    /// **The undo** restores the watch, and through `WalletStore.add`'s own
    /// book write the placeholder entry if we took it — identically, because
    /// the fold only ever takes an entry whose whole content was that
    /// placeholder. It cannot restore the rows `FollowPrune` deleted, so it
    /// re-reads the chain, which is where they came from. Nothing here claims
    /// otherwise.
    static func perform(_ entry: AddressBook.Entry,
                        context: ModelContext,
                        chrome: ShellChrome,
                        bridges: BridgeStore) {
        let wallet = WalletStore.shared
        guard let i = wallet.addresses.firstIndex(where: {
            wallet.scopeMatches(entry.address, scope: $0.address)
        }) else { return }
        let watch = wallet.addresses[i]
        let gone = watch.address
        let label = watch.label
        let name = entry.name
        let inBook = AddressBook.shared.entry(for: entry.address) != nil
        // Read BEFORE the removal — after it, the entry's own fields are still
        // there, but reading them first keeps the decision a pure function of
        // what was true when the gesture happened.
        let keepsEntry = inBook && AddressBookShape.unwatchKeepsEntry(
            isPlaceholderName: WalletStore.isAutoName(entry.name, for: entry.address),
            note: entry.note,
            provenance: entry.provenance,
            networks: entry.networks)
        DSHaptic.tap()
        withAnimation(DS.Motion.standard) {
            wallet.remove(at: IndexSet(integer: i))
            if !keepsEntry { AddressBook.shared.remove(entry.address) }
        }
        FollowPrune.pruneUnwatchedWallets(context: context)
        let dropped = dropRiders(of: gone, context: context, bridges: bridges)
        let said = keepsEntry ? String(localized: "\(name), still in your book") : name
        chrome.flash(String(localized: "Stopped following"),
                     detail: dropped.isEmpty ? said
                         : said + " · " + String(localized: "\(ListFormatter.localizedString(byJoining: dropped)) disconnected"),
                     action: .init(label: String(localized: "Undo")) {
                         undo(gone, label: label, context: context)
                     },
                     seconds: 4)
    }

    /// **WHAT RODE THE WALLET LEAVES WITH IT, AT ONCE (user: "it
    /// shouldn't be optional it should happen when you unfollow
    /// automatically").** A Safe no follow reaches any more is forgotten now,
    /// not at the next launch, and the seats riding the follows are
    /// reconciled. Privy is not one of them: it is its own sign-in, and its
    /// apps stand whatever you follow (user: "with privy you have to sign
    /// in"). Returns what disconnected, for the flash.
    @discardableResult
    static func dropRiders(of address: String, context: ModelContext, bridges: BridgeStore) -> [String] {
        SafeBridge.forgetUnfollowed(context: context)
        // Safe is no seat (it is Your account), so what can
        // leave here is an app riding the follows: Peer, a card, ether.fi.
        let before = Set(bridges.bridges.map(\.name))
        bridges.reconcileWalletSeats()
        return before.subtracting(bridges.bridges.map(\.name)).sorted()
    }

    /// What Stop following acts on: the book's entry, or for Tacit's own
    /// address on Bitcoin, which the book never holds, its name in the list.
    static func entry(for address: String) -> AddressBook.Entry? {
        if let entry = AddressBook.shared.entry(for: address) { return entry }
        guard TacitBitcoin.isIt(address),
              let watch = WalletStore.shared.addresses.first(where: { WalletWatch.sameAddress($0.address, address) }) else { return nil }
        return .init(address: watch.address, name: watch.label.isEmpty ? watch.short : watch.label, addedAt: .now, kind: .wallet)
    }

    /// Puts the watch back, and goes and gets what it pruned.
    static func undo(_ address: String, label: String, context: ModelContext) {
        guard WalletStore.shared.add(address, label: label) else { return }
        DSHaptic.success()
        Task { _ = await WalletIngest.refresh(context: context) }
    }
}
