import SwiftUI
import SwiftData

/// One screen for every paste-a-token bridge — the steps to find the token,
/// a field that sends it straight to the Keychain, and proof when things
/// land. ON THE ACCOUNT PAGE since prd §639 (2026-09-06): the header, the
/// plain rows, the readers row, the roster and the exits are `AccountPage`'s;
/// this file keeps the door, the steps and the web sign-in, and hands them
/// to the chassis as the act field, the second acts and the key sheet.
struct TokenSetupScreen: View {
    let bridge: TokenBridge

    @Environment(\.modelContext) private var modelContext
    @Environment(BridgeStore.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var tokenField = ""
    @State private var syncing = false
    /// A feed toggle (or paste) during an in-flight sync sets this so the
    /// running pass loops once more instead of dropping the request.
    @State private var syncPending = false
    @State private var result: BridgeProof?
    /// The key a paste replaced, until the new one proves itself (prd §1162).
    @State private var replacedToken: String?
    @State private var replacedIdentity: String?


    /// The page's one presentation (`AccountPage.sheet`): the reach sheet,
    /// the key sheet, or a profile.
    @State private var sheet: AccountPageSheet?

    var body: some View {
        AccountPage(
            name: bridge.rawValue, seatID: bridge.bridgeID, source: bridge.source,
            state: AccountPageState.of(name: bridge.rawValue, seatID: bridge.bridgeID,
                                       connected: bridge.connected, store: store),
            // The §315 mode, back on the page it left with §639: "Not
            // connected" says nothing about what connecting will ask of you,
            // and this seat's answer changes with the bridge.
            mode: .pasteKey,
            keyed: true,
            rows: [],
            tiles: actTiles,
            teardown: {
                TokenVault.delete(bridge.tokenKey)
                bridge.onRemove()
            },
            sheet: $sheet,
            act: { actField },
            more: { EmptyView() },
            keySheet: { tokenForm }
        )
        .onAppear {
            if bridge.connected {
                Task { await sync() }
            }
        }
    }

    /// The act field, always first (prd §639). Not connected: the connect
    /// form itself. Needs reconnecting: a new token. Connected: a keyed
    /// bridge has nothing to add, so its field replaces the key.
    @ViewBuilder private var actField: some View {
        if !bridge.connected || BridgeHealth.needsReconnect(bridge.rawValue) != nil {
            connectForm
        } else {
            DSSlabField(placeholder: String(localized: "Paste a new token"), text: $tokenField,
                        actionLabel: String(localized: "Replace"),
                        secure: true, action: connect)
            BridgeSyncStatusRows(syncing: syncing,
                                 syncingLine: String(localized: "Fetching your \(bridge.noun)…"),
                                 proof: result)
        }
    }

    /// The "Your key" sheet's content — the token by hand, whole: the door,
    /// the steps, the field. The same block the not-connected act field
    /// draws, so a key is replaced through exactly the path it was pasted.
    @ViewBuilder private var tokenForm: some View {
        setupBlock()
    }

    /// The connect form. **The steps are still whole** — §186's ruling ("it's
    /// important to know what the steps are") stands, and nothing is folded
    /// behind a disclosure. What left in the §218 pass is the FURNITURE around
    /// them: two gray section labels above each control, a gray paragraph
    /// under each, and a numbered card set in body type. Every control is now
    /// a slab, the way §190 already made every other manage page — this screen
    /// was frozen when that pass ran, and stayed a Settings page while the
    /// rest of the app moved on.
    ///
    /// It is the act field before connecting (and again when the key is
    /// refused), and the Your key sheet after — the same blocks either way,
    /// never rewritten (prd §639).
    @ViewBuilder private var connectForm: some View {
        setupBlock()
    }

    /// THE WAYS IN, AS TILES (prd §1196): Get key — the door the setup card used to carry — which also unfolds
    /// the paste field it leads to. Only while there is a key to get: not
    /// connected, or the key refused. The key sheet keeps its own door, since
    /// it stands over the tiles.
    private var actTiles: [AccountTile] {
        guard !bridge.connected || BridgeHealth.needsReconnect(bridge.rawValue) != nil else { return [] }
        var out: [AccountTile] = []
        if let url = doorURL {
            out.append(AccountTile(id: "getKey", label: String(localized: "Get key"),
                                   glyph: "key.horizontal", act: {
                #if targetEnvironment(macCatalyst)
                openURL(url)
                #else
                sheet = .web(url)
                #endif
            }))
        }
        return out
    }

    /// The door above the token field: each bridge's one fixed page.
    private var doorURL: URL? { bridge.setupURL }

    private var doorTitle: String { bridge.doorTitle }

    /// Door, steps, field, proof, one sentence — in that order, because that
    /// is the order the person does them in.
    private func setupBlock(door: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            // Numbered only when there is NO door — then the list really
            // does start at 1. Under a door, numerals starting at 2 sent
            // the eye hunting for a missing 1 (ruling 2026-08-14).
            BridgeSetupCard(steps: bridge.steps,
                            startingAt: doorURL == nil ? 1 : 2,
                            numbered: doorURL == nil) {
                if door, let url = doorURL {
                    // Step one, doing itself (prd §218). This screen used to
                    // say "Open <site>/access_token" in body text and
                    // then leave you to retype it — an instruction the app
                    // could have followed on your behalf the whole time. The
                    // verb+address anatomy (2026-08-14): the big words stay
                    // short, the host sits beneath them, and the route trail
                    // lives in the steps.
                    DSSlabButton(title: doorTitle,
                                 detail: bridge.doorHost,
                                 systemImage: "arrow.up.right", url: url)
                }
            }
            DSSlabField(placeholder: bridge.placeholder, text: $tokenField,
                        actionLabel: bridge.connected ? "Replace" : "Connect",
                        secure: true, action: connect)
            BridgeSyncStatusRows(syncing: syncing,
                                 syncingLine: String(localized: "Fetching your \(bridge.noun)…"),
                                 proof: result)
        }
    }

    /// `keychainNote` is GONE (prd §639): "stays in the Keychain, goes only
    /// to X, and only to read" is said by the Your key row (where it lives)
    /// and the What it reaches row (where it goes) — as facts on rows, not a
    /// gray sentence under a field.

    private func connect() {
        let token = tokenField.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { return }
        // ANOTHER SERVICE'S KEY, said before anything is sent or stored (prd
        // §1162): the person has several dashboards open and copied from the
        // wrong one. Only a prefix the issuer publishes counts — an unstamped
        // key always goes to the provider, which decides (`KeyShape`).
        if let issuer = KeyShape.belongsElsewhere(token, pastedInto: bridge.rawValue) {
            tokenField = ""
            DSHaptic.failure()
            result = .failed(KeyShape.sentence(issuer: issuer, service: bridge.rawValue))
            return
        }
        // Pasting over an existing token is a reconnect: drop the prior key's
        // cached readings (balance, vault reach) BEFORE storing, or a paste
        // whose first sync fails leaves the new key wearing the old key's
        // numbers as if they were its own.
        // Whose account the replaced key read, put back with it on failure.
        replacedIdentity = AccountIdentity.name(for: bridge.bridgeID)
        bridge.onRemove(reconnecting: true)
        // A new key starts a new health record, so a failure below reads THIS
        // key's answer, never the last key's (`ConnectFailure`).
        BridgeHealth.forget(bridge.rawValue)
        // The key being replaced, held until the new one proves itself (prd
        // §1162): a replace that fails puts it back rather than leaving the
        // account with no key. Since keys sync, a delete here would have
        // disconnected every device — on one mistaken tap of Paste.
        replacedToken = TokenVault.get(bridge.tokenKey)
        TokenVault.set(token, for: bridge.tokenKey)
        tokenField = ""
        sheet = nil
        DSHaptic.tap()
        Task { await sync(justConnected: true) }
    }

    /// The empty-read explanation (`TokenBridge.emptyReadNote`), but only when
    /// this bridge has genuinely never landed anything. Gated on the CORPUS,
    /// not on this pass: a sync that adds 0 is the normal case for a connected
    /// bridge with no news, and showing "no cards are assigned to you" to
    /// someone whose forty cards are already in their feed would be a lie the
    /// screen tells every single sync.
    private func emptyReadNote() -> String? {
        guard let note = bridge.emptyReadNote else { return nil }
        let source = bridge.rawValue
        let landed = (try? modelContext.fetchCount(
            FetchDescriptor<Thing>(predicate: #Predicate { $0.source == source })))
            // A fetch that failed is not evidence of an empty account — stay
            // quiet and let the ordinary "Up to date" stand.
            ?? 1
        return landed == 0 ? note : nil
    }

    private func sync(justConnected: Bool = false) async {
        // A feed toggled (or a paste) while a sync is mid-flight requeues rather
        // than being dropped — the running pass loops once more, re-reading the
        // selection, so it lands now, not next foreground.
        if syncing { syncPending = true; return }
        syncing = true
        defer { syncing = false }
        // Only the FIRST attempt of a fresh paste may retire the token; once a
        // pass has succeeded, a requeued pass that hits a network blip must not
        // discard a token we just proved works.
        var connecting = justConnected
        repeat {
            syncPending = false
            // Whose account this key reads (prd §1162) — on a fresh paste, or
            // when nothing is known yet. BEFORE the read, never after: the
            // who-am-I request is recorded in `BridgeHealth` like any other,
            // and a refusal from its endpoint alone would otherwise stand as
            // "Needs reconnecting" over a working connection. The read below answers
            // last, so its 2xx is the verdict that stands.
            if connecting || AccountIdentity.name(for: bridge.bridgeID) == nil,
               let token = bridge.credential,
               let name = await TokenWhoAmI.name(bridge, token: token) {
                AccountIdentity.set(name, for: bridge.bridgeID)
            }
            let added = await TokenIngest.refresh(bridge, context: modelContext)
            guard let added else {
                if connecting {
                    // A name learned for a key that is being discarded names
                    // nothing (it is asked again for the key put back).
                    AccountIdentity.set(nil, for: bridge.bridgeID)
                    // A fresh paste that fails doesn't stay: keeping it would show
                    // "Update"/"Remove token" for a connection that never worked and
                    // retry a dead token on every foreground.
                    if let previous = replacedToken {
                        TokenVault.set(previous, for: bridge.tokenKey)
                        AccountIdentity.set(replacedIdentity, for: bridge.bridgeID)
                    } else {
                        TokenVault.delete(bridge.tokenKey)
                    }
                    replacedToken = nil
                    // What the provider actually said, and so what to do
                    // about it (prd §1162) — four remedies, not one sentence.
                    let status = BridgeHealth.record(for: bridge.rawValue)?.lastStatus
                    // A discarded key leaves no record behind: its refusal is
                    // not a connection that broke (prd §1162).
                    BridgeHealth.forget(bridge.rawValue)
                    // `.failed`, not `.says`: the old sentence drew in the
                    // success green, a failure wearing the colour of a win.
                    result = .failed(ConnectFailure.from(status: status).sentence(bridge.rawValue))
                } else {
                    // A background re-sync of an already-connected bridge failed. The
                    // user didn't just paste anything, so don't accuse the empty field
                    // — say what actually happened: the saved token or the network.
                    result = .failed(String(localized: "Couldn't refresh \(bridge.rawValue) just now — your saved token may need renewing."))
                }
                return
            }
            replacedToken = nil
            connecting = false
            result = added > 0 ? .says(String(localized: "\(added) \(bridge.noun) in")) : emptyReadNote().map(BridgeProof.says) ?? .upToDate
            let proof = added > 0
                ? String(localized: "\(added) \(bridge.noun) in")
                : String(localized: "Synced just now")
            if store.registerConnected(id: bridge.bridgeID, name: bridge.rawValue,
                                       proof: proof) {
                DSHaptic.success()
                // The handshake, acknowledged: the icon coin-flips in time with
                // the haptic. Gated on `registerConnected` returning true — the
                // seat really changed — so a routine re-sync of a live bridge
                // never celebrates.
            }
        } while syncPending
    }
}
