import SwiftUI
import SwiftData

/// THE WALLET'S FOLLOW, Social's Follow carried over: a
/// tray with the field at the bottom on glass, raised in the room
/// instead of pushing the account page.
///
/// Before you type, the addresses already near your money that you don't
/// follow (`WalletFollowSuggest`): who you moved money with twice or more in
/// sixty days, then the names in your book. As you type, your own people by
/// name first (owner, 2026-12-21), then the address or name the field holds, resolved through the one spelling the account page's
/// field uses (`WalletFollow`), with its lookalike and checksum warnings. A
/// follow is private — nothing is written anywhere.
///
/// One page in two frames: in the + the row you tap is your answer and the
/// thread ends on it; from the Wallet the tray stays open, each row's + a tick
/// once followed.
///
/// Optional environment only: on Mac Catalyst a sheet's content is evaluated
/// where the presenter's `.environment` has not reached.
struct WalletFollowSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ShellChrome.self) private var chrome: ShellChrome?
    @Environment(BridgeStore.self) private var store: BridgeStore?

    @State private var query = ""
    @State private var near: [WalletFollowSuggest.Suggestion] = []
    /// Everyone a typed name is looked for in: `near` past its six, then the
    /// wallets you follow already.
    @State private var yours: [WalletFollowSuggest.Suggestion] = []
    @State private var preview: WalletFollow.Resolution? = nil
    @State private var previewFor = ""
    @State private var searching = false
    @State private var following: Set<String> = []
    @State private var justFollowed: String? = nil
    /// The account followed last: the Wallet lands on it as the tray
    /// closes, its balance rolling in as the read lands.
    @State private var landOn: String? = nil
    /// Raised from the Wallet: closing lands on the account followed.
    var landsOnClose = false
    /// What a settled WalletConnect session shared, on its way to the picker:
    /// the tray is where you follow, so connecting is here too.
    @State private var shared: [WalletConnectBridge.ConnectedAccount] = []
    @State private var pickerOpen = false
    @State private var connectNote: String? = nil
    @FocusState private var fieldFocused: Bool

    private var book: AddressBook { AddressBook.shared }
    private var wallet: WalletStore { WalletStore.shared }

    /// Standing in the Add thread rather than a tray of its own.
    var embedded = false
    /// What was said before it, scrolling with the list.
    private var head: AnyView?
    /// The address followed and its name: the thread ends on it.
    private var added: ((String, String) -> Void)?
    /// The Safes you sign for, under the wallets you follow.
    private var safes: AnyView?
    /// One you follow already, tapped: true once its page is opening.
    private var opens: ((String) -> Bool)?
    init(landsOnClose: Bool = false) { self.landsOnClose = landsOnClose }
    func inThread(_ head: AnyView, safes: AnyView? = nil, opens: ((String) -> Bool)? = nil,
                  added: @escaping (String, String) -> Void) -> Self {
        var copy = self
        copy.embedded = true
        copy.head = head
        copy.added = added
        copy.safes = safes
        copy.opens = opens
        return copy
    }

    private var content: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let head { head }
                // In the thread, the find lists' one column (`DSTrayFew.inset`).
                Group { if trimmed.isEmpty { before } else { typed } }
                    .padding(.horizontal, embedded ? DSTrayFew.inset : 0)
            }
            .padding(.bottom, DS.Space.trayFoot)
        }
        .scrollDismissesKeyboard(.interactively)
        .dsFindField { field }
    }

    var body: some View {
        Group {
            if embedded { content } else {
                DSTray(title: String(localized: "Follow a wallet"), height: 640, detents: [.large], scrollsItself: true) {
                    // The rows and the field bring their own margin, the tray's.
                    content.padding(.horizontal, -DS.Space.s4)
                }
            }
        }
        .task { load() }
        .onDisappear {
            // Only from the Wallet's own tray: Settings opens it too, and a
            // follow there is not a trip out of Settings.
            guard landsOnClose, let landOn, let chrome else { return }
            chrome.landOnAccount(landOn)
        }
        .task(id: trimmed) { await resolve() }
        // A sheet on Catalyst does not inherit the presenter's environment,
        // and the picker reads both objects unwrapped.
        .sheet(isPresented: $pickerOpen, onDismiss: connected) {
            WalletConnectPickerSheet(shared: shared) { _ in }
            .environment(chrome)
            .environment(store)
            .padSheet()
        }
        .onAppear {
            // The words the tray's search was holding.
            if let draft = chrome?.searchDraft { query = draft; chrome?.searchDraft = nil }
            fieldFocused = !embedded
        }
    }

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var field: some View {
        DSTraySearchField(placeholder: String(localized: "Address or name"),
                          text: $query, focus: $fieldFocused, searching: searching,
                          submitLabel: .done) {
            // The paste is the common way in: an address is copied, never typed.
            // **THE SYSTEM'S PASTE:** it reads the clipboard with
            // no "Allow Paste" prompt, which a custom button raised each time.
            if UIPasteboard.general.hasStrings {
                PasteButton(payloadType: String.self) { strings in
                    if let s = strings.first { query = s }
                }
                .labelStyle(.iconOnly)
                .buttonBorderShape(.circle)
                .tint(DS.pickInk)
                .frame(minWidth: 44, minHeight: 44)
            }
        }
    }

    // MARK: - Before you type

    @ViewBuilder private var before: some View {
        // **WHAT THE FIELD TAKES, SAID UNDER THE QUESTION (owner,
        // 2026-12-23: "so a user knows").** Only names a follow can find: a
        // zk.money tag is a private wallet, with nothing to watch.
        if embedded {
            // No air over it: the names start as far under the question as
            // every other list's first line does.
            footnote(Text(".eth, .base.eth, .sol and .wei names work"), top: 0)
                .padding(.bottom, DS.Space.s2)
        }
        if !wallet.canWatchMore {
            footnote(Text("You follow \(WalletStore.watchLimit) wallets, the most there can be."))
                .padding(.bottom, DS.Space.s2)
        }
        // **YOURS STAND UNDER THE QUESTION (owner, 2026-12-22):** in the
        // thread the wallets you follow come first; one tapped opens, or
        // answers "Which wallet?".
        let mine = added == nil ? [] : Array(wallet.followed.prefix(DSTrayFew.yours))
        let mineKeys = Set(mine.map { WalletFollowSuggest.key(AddressBook.key(for: $0.address)) })
        let others = near.filter { !mineKeys.contains(WalletFollowSuggest.key($0.address)) }
        let connects = WalletConnectBridge.isAvailable && wallet.canWatchMore && !DemoMode.isActive
        if !mine.isEmpty || !others.isEmpty || connects {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(mine) { one in
                    row(address: one.address, name: one.label.isEmpty ? nil : one.label)
                }
                // No heading over them (user: "get rid of 'near your money' that
                // is so weird").
                ForEach(others, id: \.address) {
                    row(address: $0.address, name: $0.name)
                }
                // **Connect a wallet, every time.** This was kept to
                // a first run because a card overlapped the page's Connection row,
                // and a later change moved Follow here without it — so anyone already
                // following a wallet had no way to connect another. The demo reaches
                // nothing, so the row is not drawn there. Under the names: it is
                // your own wallet in another app, and the names are who you came for.
                if connects {
                    ConnectWalletRow(onFound: { found in
                        connectNote = nil
                        shared = found
                        pickerOpen = true
                    }, onNote: { text, _ in connectNote = text })
                    .padding(.horizontal, DS.Space.s4)
                }
            }
            .threadPlate()
        }
        if let connectNote {
            footnote(Text(verbatim: connectNote))
        }
        if let safes { safes.padding(.horizontal, DS.Space.s4).padding(.top, DS.Space.s4) }
    }

    // MARK: - As you type

    /// Your own people the words name, or whose address ends as typed.
    private var matches: [WalletFollowSuggest.Suggestion] {
        let needle = AddressesSection.fold(trimmed)
        return yours.filter {
            AddressesSection.fold($0.name ?? "").contains(needle)
                || (needle.count >= 3 && $0.address.count > needle.count && $0.address.lowercased().hasSuffix(needle))
        }
    }

    @ViewBuilder private var typed: some View {
        let mine = matches
        if !mine.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(mine, id: \.address) { row(address: $0.address, name: $0.name) }
            }
            .threadPlate()
        }
        if let twin = book.lookalikes(of: trimmed).first {
            warning(String(localized: "Looks like \(twin.name), but differs. Check every character."))
        } else if AddressSafety.checksum(trimmed) == .failed {
            warning(String(localized: "Checksum fails: a character is wrong."))
        } else if previewFor == trimmed, let preview {
            switch preview {
            case .found(let target):
                let known = book.entry(for: target.address)
                if !mine.contains(where: { WalletFollowSuggest.key($0.address) == WalletFollowSuggest.key(target.address) }) {
                    row(address: target.address,
                        name: known?.name ?? target.worldAppName ?? (target.label.isEmpty ? nil : target.label),
                        unknown: known == nil && target.address == trimmed, target: target)
                        .threadPlate()
                }
            // Not said over somebody of yours who answers the name.
            case .missed(let note): if mine.isEmpty {
                footnote(Text(verbatim: note))
            }
            }
        } else if mine.isEmpty,
                  NameResolve.followTarget(of: trimmed) != nil || book.looksLikeAddress(trimmed) {
            // A name or an address being asked about — during the debounce
            // too, so a valid name never reads as nothing.
            HStack(spacing: DS.Space.s2) {
                DSSpinner(size: .mini)
                Text("Looking up \(trimmed)…")
                    .dsText(.subhead15).foregroundStyle(DS.textTertiary)
                    .lineLimit(1)
            }
            .padding(.horizontal, DS.Space.s4)
            .padding(.top, DS.Space.s4)
        }
    }

    private func footnote(_ text: Text, top: CGFloat = DS.Space.s4) -> some View {
        DSFootnote(text)
            .padding(.horizontal, DS.Space.s4)
            .padding(.top, top)
    }

    private func warning(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
            Image(systemName: "exclamationmark.triangle.fill")
                .dsGlyph(.caption)
                .foregroundStyle(DS.destructive)
            Text(text)
                .dsText(.subhead15).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, DS.Space.s4)
        .padding(.top, DS.Space.s4)
    }

    /// One line, as Contacts draws it: the face, the name, the address's tail.
    /// The whole row follows.
    private func row(address: String, name: String?, unknown: Bool = false,
                     target: WalletFollow.Target? = nil) -> some View {
        let on = following.contains(WalletFollowSuggest.key(address))
        let title = name ?? WalletStore.shortAddress(address)
        // The thread's lists all say "already yours" with the same tick.
        let ticked = on && added != nil
        let trail: String? = ticked ? nil
            : unknown ? String(localized: "New address")
            : name == nil ? nil : AddressTail.short(address)
        return Button {
            follow(target ?? WalletFollow.Target(address: address, label: name ?? "", chain: nil))
        } label: {
            HStack(spacing: DS.Space.s3) {
                face(address)
                Text(verbatim: title).dsText(.body20)
                    .foregroundStyle(DS.textPrimary).lineLimit(1)
                    .layoutPriority(1)
                Spacer(minLength: DS.Space.s2)
                if let trail {
                    Text(verbatim: trail).dsText(.subhead15)
                        .foregroundStyle(DS.textTertiary).lineLimit(1)
                }
                if ticked {
                    Image(systemName: "checkmark")
                        .dsGlyph(.body)
                        .foregroundStyle(DS.textTertiary)
                        .accessibilityLabel(Text("Following"))
                }
                // Several can be followed from the tray, so each says whether
                // it is; in the thread the tap is the answer.
                if added == nil {
                    DSFollowMark(on: on, dimmed: !wallet.canWatchMore,
                                 bounce: justFollowed == WalletFollowSuggest.key(address))
                }
            }
            .frame(minHeight: DSFeed.headHeight)
            .padding(.vertical, FeedScreen.rowAir)
            .padding(.horizontal, DS.Space.s4)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        // In the thread one you follow is still an answer.
        .disabled(on ? added == nil : !wallet.canWatchMore)
        .accessibilityLabel(Text(on ? String(localized: "Following \(title)")
                                    : String(localized: "Follow \(title)")))
    }

    /// The face the person wears in Contacts, when they are there.
    @ViewBuilder private func face(_ address: String) -> some View {
        if let known = ContactIndexSources.contact(forKey: Identity.make(.wallet, address).key) {
            ContactFace(contact: known, size: DS.Face.list)
        } else {
            WalletFace(address: address, size: DS.Face.list, circular: true)
        }
    }

    // MARK: - Following

    /// The picker closed. In the thread, a wallet it followed is the answer.
    private func connected() {
        let before = following
        load()
        guard let added, let new = shared.first(where: {
            wallet.watches($0.address) && !before.contains(WalletFollowSuggest.key($0.address))
        }) else { return }
        added(new.address, WalletStore.shortAddress(new.address))
    }

    private func follow(_ target: WalletFollow.Target) {
        if let added, following.contains(WalletFollowSuggest.key(target.address)) {
            if opens?(target.address) == true { return }
            added(target.address, target.label.isEmpty ? WalletStore.shortAddress(target.address) : target.label)
            return
        }
        guard !DemoMode.isActive else {
            chrome?.flash(String(localized: "Following works once you leave the demo."))
            return
        }
        switch WalletFollow.follow(target) {
        case .added:
            // Watching is consent: the wallet-riding seats reflect
            // it now, not at the next foreground.
            store?.reconcileWalletSeats()
            following.insert(WalletFollowSuggest.key(target.address))
            justFollowed = WalletFollowSuggest.key(target.address)
            landOn = target.address
            // The success flash carries the one buzz.
            let name = target.label.isEmpty ? WalletStore.shortAddress(target.address) : target.label
            if let added { added(target.address, name) }
            else { chrome?.flash(String(localized: "Following \(name)"), tone: .success) }
            let context = modelContext
            Task { _ = await WalletIngest.refresh(context: context) }
        case .alreadyWatching:
            following.insert(WalletFollowSuggest.key(target.address))
            // In the thread it is still the answer to "Which wallet?".
            added?(target.address, target.label.isEmpty ? WalletStore.shortAddress(target.address) : target.label)
        case .limitReached:
            chrome?.flash(String(localized: "Following \(WalletStore.watchLimit) of \(WalletStore.watchLimit)."))
        case .invalid:
            chrome?.flash(String(localized: "Not an address"), tone: .failure)
        }
    }

    // MARK: - Reading

    private func resolve() async {
        let q = trimmed
        // Whatever this pass ends on, the spinner is the LAST pass's to set:
        // a cancelled pass hands it to the one that replaced it.
        guard !q.isEmpty else { preview = nil; previewFor = ""; searching = false; return }
        // A name is asked of the network; the demo reaches nothing.
        if NameResolve.followTarget(of: q) != nil {
            guard !DemoMode.isActive else {
                previewFor = q
                preview = .missed(String(localized: "Looking up a name works once you leave the demo."))
                searching = false
                return
            }
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
        }
        searching = true
        let answer = await WalletFollow.resolve(q)
        guard !Task.isCancelled else { return }
        withAnimation(DS.Motion.standard) {
            previewFor = q
            preview = answer
        }
        searching = false
    }

    private func load() {
        following = Set(wallet.addresses.map { WalletFollowSuggest.key(AddressBook.key(for: $0.address)) })
        let source = CategoryFold.walletRoom
        let since = Date.now.addingTimeInterval(-WalletFollowSuggest.window)
        var d = FetchDescriptor<Thing>(predicate: #Predicate<Thing> {
            $0.source == source && $0.capturedAt >= since
        }, sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        d.fetchLimit = 1500
        // Only the columns the rule reads (every one named). iOS
        // 26+ only — a predicated partial fetch drops rows on 18.6.
        if #available(iOS 26.0, *) {
            d.propertiesToFetch = [\.source, \.capturedAt, \.counterpartyAddress,
                                   \.securityFlag, \.transferVenue]
        }
        // An app in the catalogue is a service by its name ("Coinbase").
        let services = Set(BridgeCatalog.offers.map { $0.name.lowercased() })
        let moves: [WalletFollowSuggest.Move] = ((try? modelContext.fetch(d)) ?? []).compactMap { t in
            guard t.isLive, let other = t.counterpartyAddress, !other.isEmpty else { return nil }
            return .init(counterparty: other, at: t.capturedAt,
                         excluded: t.securityFlag != nil || t.transferVenue != nil
                            || WalletIngest.isKnownContract(other))
        }
        let entries = book.all.map {
            WalletFollowSuggest.BookEntry(address: $0.address, name: $0.name, kind: $0.kind.rawValue,
                                          provenance: $0.provenance, addedAt: $0.addedAt,
                                          isService: services.contains($0.name.lowercased())
                                            || WalletIngest.isKnownContract($0.address))
        }
        if ContactIndexSources.contacts.isEmpty { _ = ContactIndexSources.rebuild(context: modelContext) }
        let everyone = WalletFollowSuggest.suggestions(moves: moves, book: entries, following: following,
                                                       now: .now, limit: .max)
        near = Array(everyone.prefix(WalletFollowSuggest.limit))
        yours = everyone + wallet.addresses.map {
            .init(address: $0.address, name: book.entry(for: $0.address)?.name ?? $0.label, why: .inBook(nil))
        }
    }
}
