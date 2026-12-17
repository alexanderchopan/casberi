import SwiftUI

/// TACIT IN THE CATALOGUE: ADD IT, THEN OPEN IT WITH YOUR CO-SIGNER.
///
/// Adding takes one tap and pastes nothing. It opens an account you already
/// have on Tacit when your co-signer's wallet signs for it; its money then
/// stands in Holdings › Private, its verbs in Move and its addresses on
/// Receive (prd §1981: its own Wallet page is deleted). The key is never
/// kept, so a fresh reading is your co-signer signing again: Read again.
struct TacitScreen: View {
    @Environment(BridgeStore.self) private var store
    @Environment(ShellChrome.self) private var chrome
    @Environment(HomeRoute.self) private var route
    @State private var sheet: AccountPageSheet?

    private var added: Bool { store.bridges.contains { $0.id == TacitAccount.seatID } }

    var body: some View {
        AccountPage(
            name: "Tacit", seatID: "tacit", source: "Tacit",
            state: AccountPageState.of(name: "Tacit", seatID: "tacit",
                                       connected: added, store: store),
            mode: .signIn,
            lands: false,
            connectLine: coSigner.map { String(localized: "Your co-signer connects · \(AddressTail.short($0))") }
                ?? String(localized: "Your account needs a co-signer first"),
            teardown: { TacitAccount.shared.forget() },
            sheet: $sheet,
            act: { actBlock },
            more: { EmptyView() },
            keySheet: { EmptyView() }
        )
    }

    /// Connecting, signing or reading: Read again waits.
    private var reading: Bool {
        switch TacitAccount.shared.phase {
        case .connecting, .signing, .reading: true
        default: false
        }
    }

    /// Your account's co-signer: the wallet that signs in to Tacit.
    private var coSigner: String? { YourAccountFacts.coSigners.first }

    /// **THE PAGE IS PRIVY'S (user, 2026-11-24, of a canvas, "Build A"):
    /// tiles under the name and nothing else.** A sentence under the tile
    /// raised a "Connect" card round it mid-page ("it has connect in the
    /// middle of the page is that how our others are? i don't think so");
    /// that the account is only read is said on its Wallet page.
    ///
    /// One tile, Connect, the word Tacit's own site uses (user: "their website
    /// is connect", "not sign in"). Here connecting is your co-signer's wallet signing Tacit's own message, so
    /// connecting and opening the account are one step (user, 2026-11-24, of
    /// a "Turn on" tile: "it's connect isn't it?", "shouldn't its connect
    /// screen look like however any other connect screen may look?").
    @ViewBuilder private var actBlock: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            if added {
                DSSlabButton(tile: .open, title: String(localized: "Open Tacit"),
                             detail: String(localized: "With your private money"),
                             systemImage: "arrow.up.forward.app") {
                    DSHaptic.tap()
                    land()
                }
                // Your co-signer signs, then every balance is read again.
                // Its own tile, never `.connect` (user, 2026-12-02: "there is
                // no read again", of a connected page whose tile said Connect).
                DSSlabButton(tile: reading ? .reading : .readAgain, title: reading ? String(localized: "Reading…") : String(localized: "Read again"),
                             detail: coSigner.map { AddressTail.short($0) } ?? String(localized: "Your account needs a co-signer first"),
                             systemImage: "arrow.clockwise",
                             enabled: !reading && coSigner != nil && !DemoMode.isActive) {
                    DSHaptic.tap()
                    if let coSigner { Task { await TacitAccount.shared.open(coSigner: coSigner) } }
                }
                // Starfish has a key of its own: its signature is asked for
                // here alone, once Tacit has been read.
                if let coSigner, TacitAccount.shared.isMine {
                    DSSlabButton(tile: TacitStarfish.shared.isBusy ? .reading : .readAgain,
                                 title: TacitStarfish.shared.isBusy ? String(localized: "Reading…") : String(localized: "Read Starfish"),
                                 detail: starfishLine, systemImage: "arrow.clockwise",
                                 enabled: !reading && !TacitStarfish.shared.isBusy && !DemoMode.isActive) {
                        DSHaptic.tap()
                        Task { await TacitStarfish.shared.read(coSigner: coSigner) }
                    }
                }
            } else {
                DSSlabButton(tile: .connect, title: String(localized: "Connect with your co-signer"),
                             detail: coSigner.map { AddressTail.short($0) } ?? String(localized: "Your account needs a co-signer first"),
                             systemImage: "link",
                             enabled: coSigner != nil || DemoMode.isActive, action: signIn)
            }
        }
    }

    /// What Read Starfish says under its name: where the read is, why it
    /// stopped, what was found, or what the tap asks for.
    private var starfishLine: String {
        switch TacitStarfish.shared.phase {
        case .connecting: return String(localized: "Connecting privately…")
        case .signing: return String(localized: "Waiting on your co-signer")
        case .reading: return String(localized: "Tacit's second chain")
        case .failed(let why): return why
        case .idle: break
        }
        guard let read = TacitStarfish.shared.reading else { return String(localized: "Your co-signer signs once") }
        let coins = read.held.map { "\(TacitAccountRows.amount($0.amount)) \($0.symbol)" }
        return coins.isEmpty ? String(localized: "Nothing there") : coins.joined(separator: " · ")
    }

    /// **OPEN LEAVES THIS PAGE (user, 2026-12-02: "there is also an 'open'
    /// button that doesn't do anything").** It set the room request under
    /// the Apps page, so the landing happened out of sight. As every app
    /// page's `enterRoom`: the page goes, then Tacit's place, Holdings ›
    /// Private (`RoomAccounts`' `.privateHoldings`).
    private func land() {
        route.closeConnectForm()
        route.path = []
        chrome.sourceRequest = TacitAccount.name
    }

    /// Adds the app, lands on its Wallet page and asks your co-signer to
    /// open the account there, where the asking and the reading are shown.
    private func signIn() {
        DSHaptic.success()
        store.registerConnected(id: TacitAccount.seatID, name: TacitAccount.name,
                                proof: String(localized: "Read only"))
        land()
        if let coSigner, !DemoMode.isActive {
            Task { await TacitAccount.shared.open(coSigner: coSigner) }
        }
    }
}
