import SwiftUI
import SwiftData
// `RPCID`, for the pasted ask that rides the paired ask's shape.
import WalletConnectSign

/// Safe, connected — the pending signature queue for any Safe you watch
/// directly, or any Safe that watches one of your own wallets as a signer
/// (2026-07-30). A Safe multisig has no account of its own to sign into —
/// signing happens in the person's own Safe app — so the seat rides the
/// watched wallets the way Peer/0xBow do, and connecting is one switch.
/// Unlike those two, this seat is gated on an ACTUAL detected Safe
/// (`SafeBridge.detectedCount()`), not on a wallet merely being watched:
/// most wallets are neither a Safe nor a Safe signer, and a seat claiming
/// otherwise would be fake status (the same divergence every card seat
/// makes for the same reason).
struct SafeScreen: View {
    /// Inside a sheet's stack the next step pushes.
    @Environment(\.dsInSheetStack) private var inSheetStack
    @Environment(\.modelContext) private var modelContext
    @Environment(BridgeStore.self) private var store
    // This window's stack (per-window since `SceneState`).
    @Environment(HomeRoute.self) private var route
    @Environment(ShellChrome.self) private var chrome
    @State private var syncing = false
    @State private var lastResult: BridgeProof?
    /// Whether `lastResult` is a failure (Peer's old screen's audit,
    /// 2026-07-31): hardcoding `false` painted "Couldn't reach Safe" in
    /// confirm green with the count-up animation.
    /// Redrawn on create/delete — `SignerKey.address()` reads UserDefaults,
    /// which SwiftUI does not observe.
    @State private var signerAddress: String? = SignerKey.address()
    @State private var signerError: String?
    /// Whether the KEY is still there, not just whether we remember its
    /// address — see `SignerKey.Presence`. Costs no biometric prompt.
    @State private var signerPresence: SignerKey.Presence = SignerKey.presence()
    /// What this phone signs for, and whether losing it would end any of it.
    /// Nil until the read answers; an unreachable read says so rather than
    /// drawing an all-clear.
    @State private var signerStanding: SafeSigner.StandingReport?
    /// What the pending queue owes each co-signer, and how many transactions
    /// there are to owe anything on.
    ///
    /// **Held in `@State`, refreshed on appear and after a sync, NEVER read
    /// from the body.** Both numbers come off `SafeBridge`'s tracking store,
    /// which is a `UserDefaults` read plus a JSON decode — cheap once and a
    /// per-row cost inside a computed property the body evaluates (the per-row rule,
    /// and the rule that a fetch belongs in `onAppear`/`.task` and never in
    /// something a body reads). The first cut of this feature did exactly that
    /// and decoded the store once per roster row per render.
    @State private var queueReading: (outstanding: [String: Int], pending: Int) = ([:], 0)

    // MARK: The Secure Enclave key, the paired apps, the guarded wallets

    /// The Secure Enclave owner: whether the key is there, the
    /// proxy address the factory answered with, and whether this chain can
    /// take the route at all. Read on appear, never in the body.
    @State private var enclavePresence: SafeEnclaveKey.Presence = SafeEnclaveKey.presence()
    @State private var enclaveAddress: String? = SafeEnclaveSigner.anyCachedAddress()
    /// nil until the chain answers; false is a chain with no factory.
    @State private var enclaveRoute: Bool?
    @State private var confirmDisconnect: SafePeer.PeerSession?
    /// A pasted typed-data request (tier 0), read into the same ask sheet a
    /// paired app's request opens. Its tray hands the ask to `readAsk`, and
    /// the page raises it once the tray has gone (one screen, one sheet).
    @State private var pastedAsk: SafePeer.PendingAsk?
    @State private var readAsk: SafePeer.PendingAsk?
    #if DEBUG
    /// `-safeKeysSample YES`: both keys drawn as made, over sample addresses,
    /// because a simulator has no Secure Enclave and no Safe to sign for.
    /// Nothing is made, stored or deleted.
    @State private var sample = false
    #endif
    /// What this phone guards, read live off each module on appear.
    @State private var guards: [SafeRecoverySigner.GuardStanding] = []
    @State private var confirmForgetGuard: GuardianLedger.Entry?

    private var hasWallets: Bool { !WalletStore.shared.addresses.isEmpty }
    /// A queue to read: a watched wallet, or this phone's own key, which is an
    /// owner in its own right — the co-signer's Safes are read
    /// with no wallet watched at all.
    private var canSync: Bool { hasWallets || SafeSigner.hasAnyKey }
    /// A key to pair an app to or read a request for.
    private var hasKey: Bool {
        #if DEBUG
        if sample { return true }
        #endif
        return SafeSigner.hasAnyKey
    }
    private var walletCount: Int { WalletStore.shared.addresses.count }
    private var safeCount: Int { SafeBridge.detectedCount() }

    /// The page's one presentation (`AccountPage.sheet`).
    @State private var sheet: AccountPageSheet?

    var body: some View {
        AccountPage(
            name: "Safe", seatID: "safe", source: SafeBridge.sourceName,
            state: AccountPageState.of(name: "Safe", seatID: "safe",
                                       connected: safeCount > 0, store: store),
            mode: .watchedWallets,
            // WHO YOU SIGN WITH is the roster. Safe earned its own source in
            // a later amendment (it used to land under "Wallet"), so there is a
            // real room and a real list. READ rows, so no Remove: a co-owner
            // is a fact about the Safe, and a swipe offering to drop one would
            // be a control that cannot do what it says. The "You" pill lands
            // on this phone's own signing address where it is an owner.
            rows: rows,
            // NOTHING TO TEAR DOWN: this seat reads whatever
            // wallets are watched and holds no store of its own. The signing
            // key is NOT torn down here — it is deleted by its own dialog,
            // which says why, because that undo is somebody ELSE's on-chain
            // transaction.
            cardSheet: { id in AnyView(card(id)) },
            teardown: {},
            sheet: $sheet,
            act: {
                // NAMED SECTIONS OF LINES: seven blocks stood
                // here unnamed. The lines start at the page's edge, under
                // their section's name, so the act's glyph column
                // is given back.
                Group {
                    connectBlock
                    keysBlock
                    #if DEBUG
                    signPreview
                    #endif
                    pairBlock
                    guardsBlock
                }
                .environment(\.accountActInset, 0)
                // Under the page's title and its More card's name.
                .padding(.horizontal, DS.Space.s3)
            },
            more: { EmptyView() },
            keySheet: { EmptyView() }
        )
        .onAppear {
            // Watching is consent: keep the catalog seat honest on
            // appear, and refresh the queue if a wallet's watched.
            store.reconcileWalletSeats()
            if canSync { Task { await sync() } }
            signerAddress = SignerKey.address()
            signerPresence = SignerKey.presence()
            readQueue()
            if SafeSigner.hasAnyKey {
                Task { signerStanding = await SafeSigner.standing() }
                SafePeer.startIfNeeded { modelContext }
            }
            enclavePresence = SafeEnclaveKey.presence()
            enclaveAddress = SafeEnclaveSigner.anyCachedAddress()
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "safeKeysSample") {
                sample = true
                signerAddress = "0x7c3A91e0B5d24F86a1C3E5b7d9f0A2C4E6B84f2a"
                signerPresence = .present
                enclaveAddress = "0x19bD02c7E4a6F81b3D5c7E9a1B3d5F7092e6c0d1"
                enclavePresence = .present
                enclaveRoute = true
                signerStanding = SafeSigner.StandingReport()
                // `-safeCard key.signer|key.enclave|pair|request`: one of the
                // page's trays raised at mount.
                if let id = UserDefaults.standard.string(forKey: "safeCard"), !id.isEmpty {
                    NSLog("[Casberi] safeCard: %@", id)
                    sheet = .card(id: id)
                }
                return
            }
            if let kind = UserDefaults.standard.string(forKey: "pairVerifyProbe"), !kind.isEmpty {
                SafePeer.previewCheck(kind)
            }
            #endif
            Task { await readEnclave() }
            Task { await readGuards() }
        }
        .dsOneSheet(item: $pastedAsk, pushes: { _ in inSheetStack }) { ask in
            SafeAskSheet(ask: ask, paired: false)
                .environment(chrome)
        }
        .confirmationDialog("Disconnect this app?",
                            isPresented: Binding(get: { confirmDisconnect != nil },
                                                 set: { if !$0 { confirmDisconnect = nil } }),
                            titleVisibility: .visible) {
            Button("Disconnect", role: .destructive) {
                if let session = confirmDisconnect {
                    Task { await SafePeer.disconnect(topic: session.topic) }
                }
                confirmDisconnect = nil
            }
            Button("Cancel", role: .cancel) { confirmDisconnect = nil }
        } message: {
            Text("Pair again with a new link.")
        }
        .confirmationDialog("Stop guarding this account?",
                            isPresented: Binding(get: { confirmForgetGuard != nil },
                                                 set: { if !$0 { confirmForgetGuard = nil } }),
                            titleVisibility: .visible) {
            Button("Forget it here", role: .destructive) {
                if let entry = confirmForgetGuard { GuardianLedger.forget(entry) }
                confirmForgetGuard = nil
                Task { await readGuards() }
            }
            Button("Cancel", role: .cancel) { confirmForgetGuard = nil }
        } message: {
            Text("Forgets it here. The module lists this phone until the owner revokes it.")
        }
    }


    // MARK: - Connect (automatic — no switch)

    /// No toggle: a Safe has no account to sign into, so watching a wallet —
    /// either the Safe itself, or one of its signers — IS the consent to
    /// read its queue. With wallets watched, the row states the fact and
    /// doors to the wallet manager; with none, it's the invitation to watch
    /// one.
    @ViewBuilder private var connectBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            section(String(localized: "Following"))
            sectionBubble {
            if hasWallets {
                AccountLine(label: String(localized: "Addresses"), value: "\(walletCount)", end: .opens) {
                    route.pushBridge(.wallet)
                }
            } else {
                AccountLine(label: String(localized: "Addresses"), end: .acts(String(localized: "Follow"))) {
                    route.pushBridge(.wallet)
                }
            }
            if safeCount > 0 {
                AccountLine(label: String(localized: "Safes"), value: "\(safeCount)")
            }
            BridgeSyncStatusRows(syncing: syncing,
                                 syncingLine: String(localized: "Reading your Safe's queue…"),
                                 proof: lastResult)
            if safeCount == 0 {
                DSSlabNote(text: String(localized: "Follow a Safe or one of its signers."), plain: true)
            }
            }
        }
    }

    /// A section's lines stand in one bubble, on the opening card's edge
    /// and in its grey, as every Wallet page's sections do. The name stays
    /// over it at the left edge.
    private func sectionBubble<Rows: View>(@ViewBuilder _ rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 0) { rows() }
            .padding(.horizontal, DS.Space.s4)
            .padding(.vertical, DS.Space.s2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HomeLensStack.front, in: HomeLensStack.shape)
            // A card in the money card's grey has its lit edge.
            .cardEdge(HomeLensStack.shape)
            .padding(.horizontal, -DS.Space.s4)
    }

    /// A section's name: the section rung, at the page's
    /// edge, its lines under it.
    private func section(_ name: String) -> some View {
        Text(verbatim: name)
            .dsText(.heading24)
            .foregroundStyle(DS.textPrimary)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, minHeight: AccountLines.pitch, alignment: .bottomLeading)
            .padding(.top, DS.Space.s4)
            .padding(.bottom, DS.Space.s1)
    }

    /// The page's trays, through its one presentation (`AccountPageSheet.card`).
    @ViewBuilder private func card(_ id: String) -> some View {
        switch id {
        case SafeKeyTray.Key.signer.rawValue:
            SafeKeyTray(key: .signer, address: signerAddress, erased: signerPresence == .destroyed,
                        standing: signerStanding,
                        onDelete: {
                            if !isSample { SignerKey.delete(); forgetKeyNames() }
                            signerAddress = nil
                            signerPresence = .none
                            signerError = nil
                        },
                        onRemake: {
                            SignerKey.delete()
                            signerAddress = nil
                            signerPresence = .none
                            makeSigner()
                        })
                .environment(chrome)
        case SafeKeyTray.Key.enclave.rawValue:
            SafeKeyTray(key: .enclave, address: enclaveAddress, erased: enclavePresence == .destroyed,
                        standing: signerStanding,
                        onDelete: {
                            if !isSample { SafeEnclaveKey.delete(); forgetKeyNames() }
                            enclavePresence = .none
                            enclaveAddress = nil
                        },
                        onRemake: {
                            SafeEnclaveKey.delete()
                            enclavePresence = .none
                            enclaveAddress = nil
                            makeEnclaveKey()
                        })
                .environment(chrome)
        case "pair":
            SafePairTray().environment(chrome)
        case "request":
            SafeRequestTray(address: signerAddress ?? enclaveAddress ?? "") { readAsk = $0 }
                .environment(chrome)
                // The tray has gone: raise what it read.
                .onDisappear {
                    if let ask = readAsk {
                        readAsk = nil
                        pastedAsk = ask
                    }
                }
        default:
            EmptyView()
        }
    }

    private var isSample: Bool {
        #if DEBUG
        return sample
        #else
        return false
        #endif
    }


    // MARK: - This phone as a signer

    /// The whole setup, and it is one tap and an address.
    ///
    /// **No form and no toggle** — the tripwire: the moment a connect page
    /// grows a switch it is the connect screen that was deleted. Making the key is
    /// a verb with a visible outcome; whether this phone is actually an owner
    /// is read from the CHAIN at sign time, never claimed here, because a
    /// green "connected" that the Safe does not agree with is the fake
    /// status in the one place believing it costs money.
    ///
    /// It states the two costs every other wallet app trains people not to
    /// expect: there is no recovery phrase, and re-enrolling Face ID destroys
    /// the key. Both are the security model rather than omissions — a phrase
    /// in a drawer is a second phone, and a key that survives a new face is a
    /// key that stopped meaning "this phone's yes".
    @ViewBuilder private var keysBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            section(String(localized: "This phone signs"))
            sectionBubble {
            keyLine(.signer, made: signerAddress != nil, erased: signerPresence == .destroyed,
                    address: signerAddress, make: makeSigner)
            // **Offered only where it can be checked**: the chip exists
            // (never on a simulator) and the chain has answered that Safe's
            // passkey factory is there.
            if enclavePresence != .none || (SafeEnclaveKey.enclaveAvailable && enclaveRoute == true) {
                keyLine(.enclave, made: enclavePresence == .present, erased: enclavePresence == .destroyed,
                        address: enclaveAddress, make: makeEnclaveKey)
            }
            // An N-of-N Safe cannot be repaired after an owner is lost, so
            // it is said here about the Safe the person has.
            if let report = signerStanding, report.reachable {
                ForEach(report.needingASpareOwner, id: \.safeAddress) { safe in
                    HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                        Image(systemName: "exclamationmark.triangle.fill").dsGlyph(.body)
                            .foregroundStyle(DS.destructive)
                        DSProse.text("\(AddressTail.short(safe.safeAddress)) needs all \(safe.ownerCount) owners. Add one more as a spare.")
                            .dsText(.body20).foregroundStyle(DS.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(minHeight: AccountLines.pitch)
                }
            }
            if let signerError {
                Text(verbatim: signerError)
                    .dsText(.body20).foregroundStyle(DS.destructiveInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .settleIn()
            }
            if let keysNote { DSFootnote(prose: keysNote, scale: .page) }
            }
        }
    }

    /// The section's one sentence: what sets the two keys apart where the
    /// second is offered, else what the first costs before it is made.
    private var keysNote: String? {
        if enclavePresence == .none, SafeEnclaveKey.enclaveAvailable, enclaveRoute == true {
            return String(localized: "The key stays on this iPhone. Your other wallet pays once for setup.")
        }
        if signerAddress == nil, signerPresence != .destroyed {
            return String(localized: "No recovery phrase. Add a third owner.")
        }
        return nil
    }

    /// One key's line: Make where there is none, else its address's tail
    /// and its own page (`SafeKeyTray`), where Copy, the steps and Delete are.
    @ViewBuilder
    private func keyLine(_ key: SafeKeyTray.Key, made: Bool, erased: Bool, address: String?,
                         make: @escaping () -> Void) -> some View {
        if erased {
            AccountLine(label: key.title, value: String(localized: "Erased"), ink: DS.destructiveInk, end: .opens) {
                sheet = .card(id: key.rawValue)
            }
        } else if made {
            AccountLine(label: key.title,
                        value: address.map { AddressTail.short($0) } ?? String(localized: "reading its signer address…"),
                        end: .opens) {
                sheet = .card(id: key.rawValue)
            }
        } else {
            AccountLine(label: key.title, end: .acts(String(localized: "Make")), action: make)
        }
    }

    private func makeSigner() {
        signerError = nil
        do {
            let address = try SignerKey.create()
            signerAddress = address
            // The book is where every other address in this app is named, and
            // an unnamed hex row appearing in it later would be a mystery the
            // person cannot explain. `.smartAccount` would be a lie and
            // `.contract` doubly so: this is a plain EOA that happens to be
            // ours, which is exactly `.wallet`.
            _ = AddressBook.shared.setName(String(localized: "This phone"), for: address,
                                           provenance: "Casberi · signing key", kind: .wallet)
            signerPresence = .present
            Task { signerStanding = await SafeSigner.standing() }
            chrome.flash(String(localized: "Your signing address is ready"))
        } catch SignerKey.Failure.noBiometry {
            signerError = String(localized: "No Face ID or Touch ID, so no key.")
        } catch SignerKey.Failure.alreadyExists {
            signerAddress = SignerKey.address()
        } catch {
            signerError = String(localized: "Couldn't make the key on this device.")
        }
    }

    // MARK: - The Secure Enclave key

    /// The Secure Enclave owner. Its bytes never exist in this process,
    /// which is the one promise the signer key cannot make; the cost is that
    /// the Safe takes it only through a signer contract the desktop deploys.
    /// A deleted key's address-book name goes with it.
    private func forgetKeyNames() {
        AddressBook.shared.forgetPhoneKeys(signer: SignerKey.address(), enclaveExists: SafeEnclaveKey.exists)
    }

    private func makeEnclaveKey() {
        signerError = nil
        do {
            _ = try SafeEnclaveKey.create()
            enclavePresence = .present
            chrome.flash(String(localized: "Secure Enclave key made"), detail: String(localized: "Reading its address"))
            Task { await readEnclave() }
        } catch SafeEnclaveKey.Failure.noBiometry {
            signerError = String(localized: "No Face ID or Touch ID, so no key.")
        } catch SafeEnclaveKey.Failure.alreadyExists {
            enclavePresence = .present
        } catch {
            signerError = String(localized: "Couldn't make the key in this device's Secure Enclave.")
        }
    }

    /// The factory's answer on mainnet: whether the route exists there, and
    /// the proxy address once a key exists. Every rail chain shares the
    /// address; mainnet is asked because it is the chain the factory reached
    /// first and the one most Safes live on.
    private func readEnclave() async {
        enclaveRoute = await SafeEnclaveSigner.routeAvailable(chainId: 1)
        guard SafeEnclaveKey.exists else { return }
        if let address = await SafeEnclaveSigner.signerAddress(chainId: 1) {
            enclaveAddress = address
            _ = AddressBook.shared.setName(String(localized: "This phone (Secure Enclave)"), for: address,
                                           provenance: "Casberi · signing key", kind: .key)
            if SafeSigner.hasAnyKey { signerStanding = await SafeSigner.standing() }
        }
    }

    // MARK: - Paired apps

    /// The Safe web app, paired to this phone the way it pairs to a hardware
    /// wallet. A pasted `wc:` link in, one method offered out.
    @ViewBuilder private var pairBlock: some View {
        if let check = SafePeer.state.check { pairCheck(check) }
        if hasKey {
            VStack(alignment: .leading, spacing: 0) {
                section(String(localized: "Safe apps"))
                sectionBubble {
                ForEach(SafePeer.state.sessions) { session in
                    DSPushRow(title: Text(verbatim: session.name),
                              subtitle: Text(verbatim: String(localized: "paired · until \(session.expires.formatted(.relative(presentation: .named)))")),
                              fact: Text("Disconnect"), factTone: DS.destructiveInk, opens: false) {
                        confirmDisconnect = session
                    }
                }
                AccountLine(label: String(localized: "Pair an app"), end: .opens) { sheet = .card(id: "pair") }
                AccountLine(label: String(localized: "Read a pasted request"), end: .opens) { sheet = .card(id: "request") }
                }
            }
        }
    }

    private func pairCheck(_ check: SafePeer.PairCheck) -> some View {
        let ink = check.verdict.red ? DS.destructiveInk : DS.attentionInk
        return VStack(alignment: .leading, spacing: DS.Space.s3) {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text(verbatim: SafeSignChecks.host(check.url) ?? check.url)
                    .dsText(.subhead15).foregroundStyle(DS.textTertiary)
                Text("Pair as a co-signer").dsText(.heading24).foregroundStyle(DS.textPrimary)
            }
            if let line = SafeSignChecks.line(check.verdict) {
                Text(verbatim: line).dsText(.body20).foregroundStyle(ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if case .scam(_, let says, let really) = check.verdict {
                pairFact(String(localized: "Says it is"), says)
                pairFact(String(localized: "Really is"), really ?? String(localized: "Not known"))
            }
            Button {
                Task { await SafePeer.answer(pair: true) }
            } label: {
                Text(check.verdict == .confirmed ? "Pair" : "Pair anyway").dsText(.body20)
                    .foregroundStyle(check.verdict == .confirmed ? DS.textPrimary : ink).frame(minHeight: 44)
            }
            .buttonStyle(RowPress())
            DSSlabDoor(title: String(localized: "Don't pair"), systemImage: "xmark", opens: false) {
                Task { await SafePeer.answer(pair: false) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Its own block, apart from the rows above it.
        .padding(.vertical, DS.Space.s6)
    }

    private func pairFact(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(verbatim: label).dsText(.body20).foregroundStyle(DS.textSecondary)
            Spacer(minLength: DS.Space.s2)
            Text(verbatim: value).dsText(.body20).foregroundStyle(DS.textPrimary)
        }
        .frame(minHeight: DSFeed.headHeight)
    }

    #if DEBUG
    /// `-safeSignPreview YES`: the sign block's new parts over a
    /// sample transaction — USDC on Ethereum approved to 0xdef1…5eff for
    /// everything — because a live ask needs a Safe this phone co-signs.
    @ViewBuilder private var signPreview: some View {
        if UserDefaults.standard.bool(forKey: "safeSignPreview") {
            let spender = String(repeating: "0", count: 24) + "def1c0ded9bec7f1a1670819833240f027b25eff"
            let data = "0x095ea7b3" + spender + String(repeating: "f", count: 64)
            let tx = SafeTransaction(to: "0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48", value: "0", data: data, operation: 0,
                                     safeTxGas: "0", baseGas: "0", gasPrice: "0",
                                     gasToken: "0x0000000000000000000000000000000000000000",
                                     refundReceiver: "0x0000000000000000000000000000000000000000", nonce: 42)
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                Text(verbatim: "Approve USDC").dsText(.body20).foregroundStyle(DS.textPrimary)
                SafeSignDetails(chainId: 1, safe: "0x5A1E7C93b0d24F86a1C3E5b7d9f0A2C4E6B8d203", tx: tx,
                                calls: [(tx.to, tx.data)], words: ["Approve USDC"], opened: true)
            }
            .padding(.vertical, DS.Space.s6)
            .onAppear { NSLog("safeSignPreview| drawn") }
        }
    }
    #endif

    static func pairSentence(_ error: SafePeer.PairError) -> String {
        switch error {
        case .unavailable: return String(localized: "Pairing isn't available in this build.")
        case .noKey: return String(localized: "Make this phone a signer first.")
        case .notAPairingLink: return String(localized: "That isn't a WalletConnect pairing link.")
        case .relayRefused: return String(localized: "The relay didn't take the link — it may have expired.")
        }
    }

    // MARK: - Guarded wallets

    /// The wallets this phone has approved a recovery for, with what the
    /// module says about it now. A lone guardian is said in red: not a Safe
    /// that can lock, a phone that could take.
    @ViewBuilder private var guardsBlock: some View {
        if !guards.isEmpty {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                section(String(localized: "Guarding"))
                sectionBubble {
                ForEach(guards, id: \.wallet) { guardStanding in
                    DSPushRow(title: Text(verbatim: WalletIngest.knownLabel(for: guardStanding.wallet)
                                          ?? WalletStore.shortAddress(guardStanding.wallet)),
                              subtitle: Text(verbatim: guardLine(guardStanding)),
                              fact: Text("Forget"), factTone: DS.textTertiary,
                              subtitleTone: guardStanding.isLoneGuardian ? DS.destructiveInk : DS.textTertiary,
                              opens: false) {
                        confirmForgetGuard = GuardianLedger.Entry(chainId: guardStanding.chainId,
                                                                  module: guardStanding.module,
                                                                  wallet: guardStanding.wallet)
                    }
                }
                }
            }
        }
    }

    private func guardLine(_ g: SafeRecoverySigner.GuardStanding) -> String {
        guard g.isGuardian else { return String(localized: "no longer lists this phone as a guardian") }
        if g.isLoneGuardian {
            return String(localized: "this phone is the only guardian and could take over, so no signing")
        }
        return String(localized: "guards it with \(g.count - 1) others · \(g.threshold) needed")
    }

    private func readGuards() async {
        var out: [SafeRecoverySigner.GuardStanding] = []
        for entry in GuardianLedger.all() {
            if let standing = await SafeRecoverySigner.standing(chainId: entry.chainId,
                                                                module: entry.module, wallet: entry.wallet) {
                out.append(standing)
            }
        }
        guards = out
    }

    // MARK: - Who you sign with

    /// WHO YOU SIGN WITH — the page's roster. A Safe is the one
    /// place in this app where others act on your behalf, and the co-signers
    /// are the part of it worth recognising at a glance. Named from the
    /// address book / a linked contact where possible; short hex otherwise, never a
    /// guessed identity. Empty when no Safe is detected, so nothing claims a
    /// roster that isn't there.
    /// Reads the queue once. Called from `onAppear` and after a sync — the two
    /// moments it can have changed — never from a body.
    private func readQueue() {
        queueReading = (SafeBridge.outstandingCounts(), SafeBridge.pendingCountForRoster())
    }

    private var rows: [AccountPageShape.Row] {
        coSigners.map { address in
            AccountPageShape.Row(
                id: address,
                title: WalletIngest.knownLabel(for: address) ?? WalletStore.shortAddress(address),
                subline: sublineFor(address),
                weekCount: 0, hasNew: false,
                isYou: address.caseInsensitiveCompare(signerAddress ?? "") == .orderedSame,
                avatarURL: nil)
        }
    }

    /// What this co-signer is actually doing right now.
    ///
    /// Every row said "signs with you" — true of all of them, and therefore
    /// about none of them. The queue already knows who is holding what up
    /// (`SafeBridge.PendingSnapshot.unsignedOwners`, kept for the room head),
    /// so the roster can say it for free: no request, no new field, no
    /// CloudKit deploy.
    ///
    /// **It never says "signed everything" from an empty read.** An owner
    /// list that did not answer this pass leaves `unsignedOwners` empty, which
    /// is indistinguishable from an owner who owes nothing — so the all-clear
    /// is only drawn when there IS a live queue to have signed, and the
    /// no-queue case falls back to the standing fact.
    private func sublineFor(_ address: String) -> String {
        let waiting = queueReading.outstanding[address.lowercased()] ?? 0
        if waiting == 1 { return String(localized: "1 transaction is waiting on them") }
        if waiting > 1 { return String(localized: "\(waiting) transactions are waiting on them") }
        guard queueReading.pending > 0 else {
            return String(localized: "signs with you")
        }
        return String(localized: "signed everything pending")
    }

    /// Every OTHER owner across the detected Safes — your own watched wallets
    /// filtered out, since "who you sign with" means the other people.
    private var coSigners: [String] {
        let mine = Set(WalletStore.shared.addresses.map { $0.address.lowercased() })
        return SafeBridge.knownCoSigners().filter { !mine.contains($0.lowercased()) }
    }

    // MARK: - Actions

    /// Safe's keyless reads share one monthly pool; when it refuses, the line
    /// says only that Safe didn't answer.
    static func throttledLine(until: Date?) -> String {
        String(localized: "Couldn't reach Safe")
    }

    /// Refresh the queue for the watched wallets. The catalog seat is kept
    /// honest by `store.reconcileWalletSeats()`, not here.
    private func sync() async {
        guard canSync, !syncing else { return }
        syncing = true
        defer { syncing = false }
        let result = await SafeBridge.syncNow(context: modelContext)
        // The sync is the other moment the queue can have changed.
        readQueue()
        switch result {
        case .landed(let added):
            lastResult = .landed(added)
        case .throttled(let until, _):
            // A throttle is its own state and draws as `.says`, never
            // `.failed`: nothing is wrong with the person's Safe or
            // connection, and a "Try again" would meet the same closed gate.
            // It is never `.landed(0)`, which reads "Up to date".
            lastResult = .says(Self.throttledLine(until: until))
        case .unreachable:
            lastResult = .failed(String(localized: "Couldn't reach Safe — check your connection."))
        }
    }
}
