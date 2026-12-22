import SwiftUI
import SwiftData

/// A resolved ENS/SNS name, tied to the draft that asked for it — keyed so a
/// slow answer for "vitalik.eth" can never paint itself under a draft that
/// has since become something else.
private struct WalletResolvedDraft: Equatable {
    let input: String
    let address: String
    /// The World App username as World stores it, when that is what the
    /// draft resolved through (prd §802). Nil for every name family.
    var worldAppName: String? = nil
}

/// A typed World App username that found nobody, or could not be asked —
/// keyed to its draft like `WalletResolvedDraft`, so the preview stops
/// saying "Looking up" and says which of the two happened (prd §802).
private struct WalletMissedDraft: Equatable {
    let input: String
    let note: String
}

/// The ONE way to watch a wallet (prd §466, 2026-08-24) — paste an address,
/// resolve an ENS/SNS name, connect a wallet app, or peek at an example.
///
/// **Why this is a shared view now.** §461 put this field on `WalletScreen`
/// alone; §466 moved the roster it fed into `AddressBookScreen`, which means
/// two screens now need to be able to watch — `WalletScreen`, for the FIRST
/// wallet (setup's one act), and the book's own roster section, for the
/// second through fifth (a repeatedly). Copied, the two would answer the
/// same paste with two different sentences within a release —
/// `AddressBookScreen`'s own ruling ("copy the structure, not the type") is
/// about a screen's LAYOUT, and this is one control appearing twice.
///
/// **`showsPeekChip` is the one thing that differs by host.** The peek chip
/// exists so the whole feature demos in three seconds on a truly empty
/// install — `WalletScreen`'s job, not the roster's, where offering "peek at
/// vitalik" to somebody who already watches two wallets reads as a demo
/// prompt rather than what to do next.
struct WalletWatchField: View {
    @Environment(BridgeStore.self) private var store

    /// Called after an address was really ADDED — never after a duplicate,
    /// an error, or a cap hit. The caller decides what happens next: the
    /// setup screen routes into the room, the roster refreshes in place.
    var onWatched: () -> Void
    var showsPeekChip: Bool = false
    /// Whether the empty field offers connecting a wallet app. Off in the
    /// Wallet's own box (prd §1364), which offers watching alone.
    var showsConnect: Bool = true
    /// The connect handshake's picker is a `.sheet(item:)` this field does
    /// NOT own — `FeedScreen`'s single-presentation rule (a `.sheet` inside a
    /// row tears down whatever presented it), and this field is embedded in
    /// a `List` row on both of its hosts, each of which already carries its
    /// own `AddressBookSheetRoute` presentation. So the field hands the
    /// found accounts UP; the host decides where they land.
    var onConnectFound: ([WalletConnectBridge.ConnectedAccount]) -> Void

    @Bindable private var wallet = WalletStore.shared
    @Bindable private var book = AddressBook.shared
    @Environment(\.modelContext) private var modelContext

    @State private var newAddress = ""
    @FocusState private var addressFieldFocused: Bool
    @State private var result: String?
    @State private var resultIsError = false
    @State private var resolvedDraft: WalletResolvedDraft?
    @State private var missedDraft: WalletMissedDraft?
    /// Set when a watch would exceed the cap — an honest modal, since the
    /// field cannot show "already full" from inside itself while it is
    /// still on screen at the cap (2026-07-24, carried from `WalletScreen`).
    @State private var watchCapHit = false

    var body: some View {
        VStack(spacing: DS.Space.s2) {
            // **THE VERB IN THE FIELD, THE FORMS UNDER IT (prd §1364, user:
            // "paste or enter 0x address, .eth, .sol. or .wei name").** The
            // placeholder named them all (§512a) and was cut off at phone
            // width, so the forms moved to `formsLine` beneath. A Bitcoin
            // address still watches; the user's list leaves it unnamed.
            DSSlabField(placeholder: String(localized: "Paste or enter an address"),
                        text: $newAddress,
                        // **"Follow", to match the door that reaches this
                        // field** (user ruling, 2026-09-15: *"change all to
                        // follow address"*). The room's row and the four
                        // bridge setup screens all say `Follow address`; a
                        // verb that said `Watch` one tap later would be the
                        // same act under two words, which is the drift the
                        // ruling closes.
                        actionLabel: String(localized: "Follow"),
                        focus: $addressFieldFocused,
                        isArmed: book.looksLikeAddress(draft)
                                 || NameResolve.followTarget(of: draft) != nil,
                        // The paste fills; the preview, the lookalike and
                        // checksum notices and the armed verb then treat it
                        // exactly as typed (prd §618).
                        paste: { newAddress = $0 },
                        action: watch)
            if draft.isEmpty, result == nil {
                formsLine
            }
            fieldNotice
            addressPreview
                .animation(DS.Motion.standard, value: previewAddress)
            if let result {
                HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                    Image(systemName: resultIsError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                        .dsGlyph(.caption)
                        .foregroundStyle(resultIsError ? DS.destructive : DS.confirm)
                    Text(result)
                        .dsText(.subhead15).foregroundStyle(DS.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, DS.Space.s1)
                .transition(.opacity)
            }
            // The automatic way in. It steps aside the moment you type (prd
            // §440): it is only relevant on an empty field, so leaving it
            // under the preview would stack two ways to add one address on
            // top of each other.
            // **FIRST RUN ONLY (prd §690).** This card drew under the field on a
            // page that now carries fact rows and a directory beneath it, and
            // — a card, not a 56pt row — it overlapped "Connection". With a
            // wallet already watched the page's own Connection row is the door.
            if showsConnect, WalletConnectBridge.isAvailable, draft.isEmpty, wallet.canWatchMore,
               wallet.addresses.isEmpty {
                ConnectWalletRow(onFound: { showConnectPicker($0) },
                                 onNote: { message, isError in
                                     result = message
                                     resultIsError = isError
                                 })
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            if showsPeekChip, wallet.addresses.isEmpty, draft.isEmpty {
                peekChip
            }
        }
        .animation(DS.Motion.standard, value: draft.isEmpty)
        .task(id: draft) { await resolvePreview() }
        .alert("Following \(WalletStore.watchLimit) already", isPresented: $watchCapHit) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Stop following one first; its name stays in your book.")
        }
    }

    // MARK: - The preview

    private var draft: String {
        newAddress.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var previewAddress: String? {
        let resolved = resolvedDraft?.input == draft ? resolvedDraft?.address : nil
        // A World App username is asked before the book's own test reads the
        // draft: that test takes ANY dotted text as a name, so `laary.8938`
        // would preview as an address of its own (prd §802).
        if case .worldAppUsername? = NameResolve.followTarget(of: draft) { return resolved }
        if book.looksLikeAddress(draft) { return draft }
        return resolved
    }

    private var worldAppName: String? {
        resolvedDraft?.input == draft ? resolvedDraft?.worldAppName : nil
    }

    private var resolving: Bool {
        NameResolve.followTarget(of: draft) != nil && previewAddress == nil
            && missedDraft?.input != draft
    }

    private var draftIsUnsafe: Bool {
        !book.lookalikes(of: draft).isEmpty || AddressSafety.checksum(draft) == .failed
    }

    /// What the field takes, under it while it is empty (prd §1364).
    private var formsLine: some View {
        HStack(spacing: 0) {
            Text("0x address, or a .eth, .sol or .wei name")
                .dsText(.subhead15).foregroundStyle(DS.textSecondary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, DS.Space.s1)
    }

    @ViewBuilder
    private var fieldNotice: some View {
        if let twin = book.lookalikes(of: draft).first {
            noticeLine("exclamationmark.triangle.fill", DS.destructive,
                       String(localized: "Looks like \(twin.name) — but it's a different address. Check every character."))
        } else if AddressSafety.checksum(draft) == .failed {
            noticeLine("exclamationmark.triangle.fill", DS.destructive,
                       String(localized: "That address fails its own checksum — a character is wrong somewhere."))
        } else if let refusal = TronAddress.refusal(draft) {
            noticeLine("exclamationmark.triangle.fill", DS.destructive, refusal)
        }
    }

    private func noticeLine(_ glyph: String, _ tone: Color, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
            Image(systemName: glyph)
                .dsGlyph(.caption)
                .foregroundStyle(tone)
            Text(text)
                .dsText(.subhead15).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, DS.Space.s1)
        .transition(.opacity)
    }

    @ViewBuilder
    private var addressPreview: some View {
        if !draft.isEmpty, !draftIsUnsafe {
            if let address = previewAddress {
                let known = book.entry(for: address)
                HStack(spacing: DS.Space.s3) {
                    WalletFace(address: address, size: DS.Face.list, circular: true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(known?.name ?? worldAppName ?? draft)
                            .dsText(.body20)
                            .foregroundStyle(DS.textPrimary)
                            .lineLimit(1)
                        Text(previewFact(address: address, known: known))
                            .dsText(.subhead15).foregroundStyle(DS.textTertiary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, DS.Space.s2)
                .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
            } else if let missedDraft, missedDraft.input == draft {
                noticeLine("magnifyingglass", DS.textTertiary, missedDraft.note)
            } else if resolving {
                HStack(spacing: DS.Space.s2) {
                    DSSpinner(size: .mini)
                    Text("Looking up \(draft)…")
                        .dsText(.subhead15).foregroundStyle(DS.textTertiary)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, DS.Space.s1)
            }
        }
    }

    private func previewFact(address: String, known: AddressBook.Entry?) -> String {
        if let known, isWatched(known) { return String(localized: "Already following") }
        var parts: [String] = []
        if address != draft { parts.append(WalletStore.shortAddress(address)) }
        if known != nil { parts.append(String(localized: "already in your book")) }
        if worldAppName != nil { parts.append(NameResolve.worldAppLabel) }
        if let label = known?.kind.label { parts.append(label) }
        else if let script = BitcoinAddress.scriptKind(address) ?? BitcoinHD.kindWord(address) {
            parts.append(script)
        }
        return parts.isEmpty
            ? String(localized: "New address")
            : parts.joined(separator: " · ")
    }

    private func isWatched(_ entry: AddressBook.Entry) -> Bool {
        wallet.addresses.contains { wallet.scopeMatches(entry.address, scope: $0.address) }
    }

    private func resolvePreview() async {
        let asked = draft
        guard NameResolve.followTarget(of: asked) != nil else { return }
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled else { return }
        let answer = await WalletFollow.resolve(asked)
        guard !Task.isCancelled else { return }
        withAnimation(DS.Motion.standard) {
            // A retyped name asks again, and the new answer replaces
            // whichever half the last one left for the same draft.
            if resolvedDraft?.input == asked { resolvedDraft = nil }
            if missedDraft?.input == asked { missedDraft = nil }
            switch answer {
            case .found(let target)?:
                resolvedDraft = WalletResolvedDraft(input: asked, address: target.address,
                                                    worldAppName: target.worldAppName)
            case .missed(let note)?:
                // A name that found nobody says so; an ENS miss stays quiet
                // in the preview, as it always has, and is worded on Follow.
                if case .worldAppUsername? = NameResolve.followTarget(of: asked) {
                    missedDraft = WalletMissedDraft(input: asked, note: note)
                }
            case nil:
                break
            }
        }
    }

    // MARK: - Watching

    private var peekChip: some View {
        // A verb, so a row (prd §746).
        DSDoorRow(icon: "sparkles", label: "Peek at vitalik.eth") {
            DSHaptic.tap()
            newAddress = "vitalik.eth"
            watch()
        }
    }

    private func watch() {
        let input = draft
        guard !input.isEmpty else { return }
        Task {
            switch await WalletFollow.resolve(input) {
            case .found(let target)?:
                addWatched(target)
            case .missed(let note)?:
                resultIsError = true
                result = note
            case nil:
                // Not an address and not a name: the store words it.
                addWatched(WalletFollow.Target(address: input, label: "", chain: nil))
            }
        }
    }

    private func addWatched(_ target: WalletFollow.Target) {
        switch WalletFollow.follow(target) {
        case .added:
            // Watching is consent (prd §207): the wallet-riding seats reflect
            // it immediately, not only at the next foreground.
            store.reconcileWalletSeats()
        case .alreadyWatching:
            resultIsError = true
            result = String(localized: "Already following that address.")
            return
        case .limitReached:
            watchCapHit = true
            return
        case .invalid:
            resultIsError = true
            result = String(localized: "That doesn't look like an address.")
            return
        }
        newAddress = ""
        addressFieldFocused = false
        resultIsError = false
        result = nil
        DSHaptic.success()
        // An eager, unblocking read — the same immediate feedback `sync()`
        // gave before the roster moved off this screen. No status is shown
        // for it here: the caller (the room, or the roster section) is
        // where the outcome belongs, since that's where the reader is
        // about to look.
        Task { _ = await WalletIngest.refresh(context: modelContext) }
        onWatched()
    }

    private func showConnectPicker(_ found: [WalletConnectBridge.ConnectedAccount]) {
        guard !found.isEmpty else {
            resultIsError = true
            result = String(localized: "Your wallet approved but shared no address — paste it instead.")
            return
        }
        resultIsError = false
        onConnectFound(found)
    }
}
