import SwiftUI

/// **EXPORT KEYS (2026-12-08): every account of yours and what leaves with
/// it.** Security's Export line opens this; a line opens the one page that
/// reveals that account's key (`MoveExportKey`). Backup brings the accounts
/// back inside Casberi through iCloud Keychain; this is the other thing, a
/// key held by the person that works without Casberi or Apple.
///
/// A line says what it hands over, or the fact where nothing can be:
/// - **Safe** a private key, made new and added as an owner (prd §1493);
///   while one is out the line is its address and Remove, one at a time.
/// - **Railgun** the wallet's 24 words (`RailgunPocket.exportPhrases`), which
///   another Railgun wallet imports.
/// - **Aztec** the account's three keys (prd §1700f item 6).
/// - **Privacy Pools** nothing: 0xBow's app makes its keys from a wallet's
///   signature and takes no seed, so the balance opens in Casberi only and
///   its way out is a send.
/// - **Tacit** nothing kept: it opens with the co-signer's signature each
///   time, in Casberi or anywhere else.
struct ExportKeysTray: View {
    /// The Safe's line, as Security reads the chain: what it says, what its
    /// end does, and the tap (nil for a fact).
    let safe: (value: String?, end: AccountLineEnd, action: (() -> Void)?)
    /// Nil where there is nothing of that account to export on this device.
    let railgun: (() -> Void)?
    let aztec: (() -> Void)?
    /// Fresh receive addresses that may still hold money (improve spec
    /// 2026-12-10 item 16, `FreshExport.funded`), each opening its key.
    var fresh: [FreshAddress.Entry] = []
    var openFresh: (FreshAddress.Entry) -> Void = { _ in }

    var body: some View { secretBody.modifier(ShowsSecret()) }

    @ViewBuilder private var secretBody: some View {
        DSTray(title: String(localized: "Export keys"), height: 560, detents: [.height(560), .large]) {
            VStack(alignment: .leading, spacing: 0) {
                // **PRIVATE FIRST, IN EVERY LIST (user, 2026-12-08).**
                if Self.hasPrivate {
                    AccountSubhead(text: String(localized: "Private"))
                    // A–Z, as Receive and Account list them (design pass D39).
                    if let aztec {
                        AccountLine(label: "Aztec", value: String(localized: "3 keys"), end: .opens, action: aztec)
                    }
                    if PrivateMove.freshAvailable {
                        AccountLine(label: "Privacy Pools", value: String(localized: "In Casberi only"))
                    }
                    if RailgunPocket.available, PrivateMove.freshAvailable {
                        AccountLine(label: "Railgun",
                                    value: railgun == nil ? String(localized: "None") : String(localized: "24 words"),
                                    end: railgun == nil ? .states : .opens, action: railgun)
                    }
                    if TacitAccount.shared.shownInHoldings {
                        AccountLine(label: "Tacit", value: String(localized: "Opens with your co-signer"),
                                    short: String(localized: "Co-signer"))
                    }
                }
                AccountSubhead(text: String(localized: "Public"))
                AccountLine(label: "Safe", value: safe.value, end: safe.end, action: safe.action)
                ForEach(fresh) { entry in
                    AccountLine(label: "\(FreshExport.networkName(entry.network)) \(AddressTail.short(entry.address))",
                                value: String(localized: "Private key"), end: .opens, action: { openFresh(entry) })
                }
                DSFootnote("Each one moves that money on its own, without Face ID.")
                    .padding(.top, DS.Space.s3)
            }
            // A tray's lines stand in the column the guide's plates keep
            // their words in (design pass D39, as D38 sets the guide's head).
            .padding(.horizontal, AccountPlate<EmptyView>.bleed)
        }
    }

    private static var hasPrivate: Bool {
        PrivateMove.freshAvailable || AztecAccountStore.shared.isShown || TacitAccount.shared.shownInHoldings
    }
}
