import PhotosUI
import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// **SETTINGS, ALL OF IT IN THE + THREAD (owner, 2026-12-23: "they need to be
/// embedded not some separate world of a page you go to").** Each is a step of
/// the chat: the row you tapped is your bubble, and what it holds stands under
/// it. Going back is tapping an earlier bubble of yours.
enum SettingsAsk: Equatable {
    case you, name
    case security, exportKeys
    case privacy, nodes, node(Int)
    case data, export, delete, wipe(SettingsWipe)
    case app, language

    /// What Casberi says as it opens; nil where the rows need no question.
    @MainActor var question: String? {
        switch self {
        case .you, .security, .privacy, .data, .app: nil
        case .name: String(localized: "What should Casberi call you? It stays on \(DS.device).")
        case .exportKeys: String(localized: "Which account?")
        case .nodes: String(localized: "Which network?")
        case .node: String(localized: "What's your node's address?")
        case .export: String(localized: "Export what?")
        case .delete: String(localized: "Delete what?")
        case .wipe(let wipe): wipe.warning
        case .language: String(localized: "Which language?")
        }
    }

    /// The row you tapped, for a door that opens the thread on it.
    @MainActor var words: String {
        switch self {
        case .you: String(localized: "You")
        case .name: String(localized: "Name")
        case .security: String(localized: "Security")
        case .exportKeys: String(localized: "Export keys")
        case .privacy: String(localized: "Privacy")
        case .nodes: String(localized: "Nodes")
        case .node(let key): OwnNodeLine.all.first { $0.id == key }?.name ?? String(localized: "Nodes")
        case .data: String(localized: "Data")
        case .export: String(localized: "Export")
        case .delete: String(localized: "Delete")
        case .wipe(let wipe): wipe.word
        case .app: String(localized: "App")
        case .language: String(localized: "Language")
        }
    }

    #if DEBUG
    /// `-homeAddSetting <name>`.
    init?(named raw: String) {
        let all: [String: SettingsAsk] = [
            "you": .you, "name": .name, "security": .security, "exportKeys": .exportKeys, "privacy": .privacy,
            "nodes": .nodes, "node": .node(1), "data": .data, "export": .export, "delete": .delete,
            "wipe": .wipe(.things), "app": .app, "language": .language,
        ]
        guard let one = all[raw] else { return nil }
        self = one
    }
    #endif
}

/// Where a door elsewhere opens the thread.
enum HomeAddDoor: Equatable { case settings(SettingsAsk?), wallets }

/// **THREE WIPES, THREE VERBS (user, 2026-07-13; prd §425).** Things is your
/// data, access is the credentials Casberi holds, and the signing key exists
/// only here: each says exactly what goes and what stays before it goes.
enum SettingsWipe: Equatable {
    case things, access, signer

    var word: String {
        switch self {
        case .things: String(localized: "Things")
        case .access: String(localized: "Access")
        case .signer: String(localized: "Signing key")
        }
    }

    var warning: String {
        switch self {
        case .things: String(localized: "Your things, voice recordings, and photo — \(DS.device) and iCloud. Your app connections and keys stay. No undo.")
        case .access: String(localized: "Every token, key, and mail password held here — connected apps stop syncing and paired clients disconnect. Your things stay.\n\nPhotos and Calendar access is the system's; revoke those in \(DS.settingsAppName). No undo.")
        case .signer: String(localized: "There is no copy and no recovery phrase — this key exists only here. Have another owner swap this address out of the Safe first, or the Safe is one signature short. No undo.")
        }
    }

    var verb: String {
        switch self {
        case .things: String(localized: "Delete my things")
        case .access: String(localized: "Delete all access")
        case .signer: String(localized: "Delete the key")
        }
    }
}

/// The version a person quotes, and the store's newer one.
enum SettingsAbout {
    static var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        return "\(v) (\(b))"
    }
}

/// A page read and not set, over the thread and back to it: Who sees what
/// under Privacy, Licenses under App.
enum SettingsRead: String, Identifiable {
    case reach, licenses
    var id: String { rawValue }
}

/// A line of a Settings plate: its name white, what stands grey (owner,
/// 2026-12-22: "looking for categories not statuses"), and its end.
struct SettingsLine<Trailing: View>: View {
    let name: String
    var says: Text? = nil
    var ink: Color = DS.textPrimary
    /// The question it opens, where a chevron is true.
    var opens = true
    let act: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        Button {
            DSHaptic.selection()
            act()
        } label: {
            SettingsLineLabel(name: name, says: says, ink: ink, opens: opens, trailing: trailing)
        }
        .buttonStyle(RowPress())
        .accessibilityElement(children: .combine)
    }
}

extension SettingsLine where Trailing == EmptyView {
    init(name: String, says: Text? = nil, ink: Color = DS.textPrimary, opens: Bool = true, act: @escaping () -> Void) {
        self.init(name: name, says: says, ink: ink, opens: opens, act: act) { EmptyView() }
    }
}

/// The line itself, for a share or a photo pick that brings its own button.
struct SettingsLineLabel<Trailing: View>: View {
    let name: String
    var says: Text? = nil
    var ink: Color = DS.textPrimary
    var opens = true
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: DS.Space.s3) {
            Text(verbatim: name).dsText(.body20).foregroundStyle(ink)
                .lineLimit(1).minimumScaleFactor(0.75)
                .layoutPriority(1)
            Spacer(minLength: DS.Space.s2)
            if let says {
                says.dsText(.body20).foregroundStyle(DS.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
            trailing()
            if opens {
                Image(systemName: "chevron.right").dsGlyph(.tick, weight: .bold).foregroundStyle(DS.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        .settingsLine()
    }
}

extension SettingsLineLabel where Trailing == EmptyView {
    init(name: String, says: Text? = nil, ink: Color = DS.textPrimary, opens: Bool = true) {
        self.init(name: name, says: says, ink: ink, opens: opens) { EmptyView() }
    }
}

/// What one step of Settings holds, under its question.
struct SettingsStep: View {
    let ask: SettingsAsk
    /// The next step, and the bubble you say it with.
    let go: (SettingsAsk, String) -> Void
    /// A step answered: your words, what Casberi says, and the step it is back at.
    let settle: (String, String, SettingsAsk) -> Void
    /// Casberi says a result where you stand.
    let say: (String) -> Void
    let read: (SettingsRead) -> Void

    var body: some View {
        Group {
            switch ask {
            case .you: SettingsYou(go: go, say: say)
            case .name: removeName
            // One view for both, so Export keys keeps what Security read.
            case .security, .exportKeys: security(ask == .security ? .security : .exportKeys)
            case .privacy: SettingsPrivacy(go: go, read: read)
            case .nodes: SettingsNodes(go: go)
            case .node(let key): usePublic(key)
            case .data: SettingsData(go: go, say: say)
            case .export: SettingsExport()
            case .delete: SettingsDelete(go: go)
            case .wipe(let wipe): SettingsWipeAsk(wipe: wipe, settle: settle, say: say)
            case .app: SettingsApp(go: go, read: read)
            case .language: SettingsLanguage()
            }
        }
        .environment(\.rowPressGlows, true)
    }

    @ViewBuilder private func security(_ part: MoveSecurity.Part) -> some View {
        if let account = YourAccountDemo.shownAddress {
            MoveSecurity(part: part, account: account, openExport: { go(.exportKeys, SettingsAsk.exportKeys.words) })
        }
    }

    @ViewBuilder private var removeName: some View {
        if ProfileStore.shared.name != nil {
            HomeAddReply(words: String(localized: "Remove it")) {
                ProfileStore.shared.name = nil
                settle(String(localized: "Remove it"), String(localized: "Your name is gone"), .you)
            }
        }
    }

    /// Back to the public nodes, where one of yours is in use.
    @ViewBuilder private func usePublic(_ key: Int) -> some View {
        if OwnNodeModel.shared.checking.contains(key) {
            DSSpinner().frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(Text("Asking it"))
        } else if OwnNodeModel.shared.settings.nodes[String(key)] != nil {
            HomeAddReply(words: OwnNode.usePublic) {
                OwnNodeModel.shared.useList(key: key)
                settle(OwnNode.usePublic, String(localized: "Back to the public nodes"), .nodes)
            }
        }
    }

}

// MARK: - You// MARK: - You

/// Your name and photo: what Casberi greets you with as it opens.
private struct SettingsYou: View {
    let go: (SettingsAsk, String) -> Void
    let say: (String) -> Void
    @State private var picking = false
    @State private var selection: PhotosPickerItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsLine(name: String(localized: "Name"),
                         says: ProfileStore.shared.name.map { Text(verbatim: $0) } ?? Text("Add")) {
                go(.name, SettingsAsk.name.words)
            }
            SettingsLine(name: String(localized: "Photo"), opens: ProfileStore.shared.avatar != nil, act: { picking = true }) {
                if ProfileStore.shared.avatar == nil {
                    Text("Add").dsText(.body20).foregroundStyle(DS.textSecondary)
                    AccountLine<EmptyView>.chevron
                } else {
                    YouFace(size: SettingsPlate.mark).accessibilityHidden(true)
                }
            }
            if ProfileStore.shared.avatar != nil {
                SettingsLine(name: String(localized: "Remove photo"), ink: DS.destructiveInk, opens: false) {
                    withAnimation(DS.Motion.standard) { ProfileStore.shared.avatar = nil }
                }
            }
        }
        .settingsPlate()
        .photosPicker(isPresented: $picking, selection: $selection, matching: .images)
        .onChange(of: selection) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    withAnimation(DS.Motion.standard) { ProfileStore.shared.avatar = ProfileStore.prepared(image) }
                } else {
                    say(String(localized: "That photo couldn't be read"))
                }
                selection = nil
            }
        }
    }
}

// MARK: - Privacy

private struct SettingsPrivacy: View {
    let go: (SettingsAsk, String) -> Void
    let read: (SettingsRead) -> Void
    @AppStorage("privacy.hidePreviews") private var hidden = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AccountLine(label: String(localized: "Hide previews")) {
                AccountOnOff(on: hidden) { hidden = $0 }
                    .accessibilityLabel(Text("Hide previews"))
            }
            .settingsLine()
            SettingsLine(name: String(localized: "Nodes"), says: Text(verbatim: standing)) {
                go(.nodes, SettingsAsk.nodes.words)
            }
            SettingsLine(name: String(localized: "Who sees what")) { read(.reach) }
        }
        .settingsPlate()
        .task { OwnNodeModel.shared.load() }
    }

    private var standing: String {
        let mine = OwnNodeModel.shared.settings.networks
        return mine == 0 ? OwnNode.publicWord
            : mine == 1 ? String(localized: "1 of yours") : String(localized: "\(mine) of yours")
    }
}

/// One network's node: yours, or the public ones.
struct OwnNodeLine: Identifiable {
    let id: Int
    let name: String
    let mark: String?
    var prompt = OwnNode.fieldPrompt
    /// What a check's answer means here, where it is not the usual sentence.
    var words: ((OwnNode.Verdict) -> (text: String, ok: Bool))? = nil
    let check: @MainActor () async -> Void

    @MainActor static var all: [OwnNodeLine] {
        let model = OwnNodeModel.shared
        var out: [OwnNodeLine] = []
        // Your Aztec account reads Aztec (prd §1700f item 3).
        if AztecAccountStore.shared.isShown {
            out.append(OwnNodeLine(id: OwnNodeStore.aztecKey, name: String(localized: "Aztec"), mark: "brand-aztec",
                                   check: { await model.checkAztec() }))
        }
        for net in YourAccountOp.networks {
            out.append(OwnNodeLine(id: net.chainId, name: net.name, mark: MoveSentence.networkMark(net),
                                   check: { await model.check(net) }))
        }
        // The beacon chain Ethereum's reads are checked against (`ChainVerify`).
        if ChainVerifyStore.available {
            out.append(OwnNodeLine(id: ChainVerify.beaconKey, name: ChainVerify.beaconTitle,
                                   mark: MoveSentence.networkMark(YourAccountOp.ethereum),
                                   prompt: ChainVerify.beaconPrompt, words: ChainVerify.beaconWords,
                                   check: { await model.checkBeacon() }))
        }
        return out
    }

    @MainActor func said(_ verdict: OwnNode.Verdict) -> (text: String, ok: Bool) {
        words?(verdict) ?? OwnNode.words(verdict, network: name, expected: id)
    }

    /// A typed address shortened to its host and port, no scheme or path.
    static func host(_ address: String) -> String {
        guard let url = URL(string: address), let host = url.host else { return address }
        return url.port.map { "\(host):\($0)" } ?? host
    }
}

private struct SettingsNodes: View {
    let go: (SettingsAsk, String) -> Void

    var body: some View {
        let nodes = OwnNodeModel.shared.settings.nodes
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(OwnNodeLine.all) { line in
                    let mine = nodes[String(line.id)]
                    Button {
                        DSHaptic.selection()
                        go(.node(line.id), line.name)
                    } label: {
                        HStack(spacing: DS.Space.s3) {
                            if let mark = line.mark { MoveRowMark(network: mark) }
                            // A host is never cut with "…": it drops under
                            // the network's name.
                            DSLineOrStack {
                                Text(verbatim: line.name).dsText(.body20).foregroundStyle(DS.textPrimary)
                            } figure: {
                                Text(verbatim: mine.map(OwnNodeLine.host) ?? OwnNode.publicWord)
                                    .dsText(.body20)
                                    .foregroundStyle(mine == nil ? DS.textSecondary : DS.textPrimary)
                            }
                            AccountLine<EmptyView>.chevron
                        }
                        .settingsLine()
                    }
                    .buttonStyle(RowPress())
                    .accessibilityElement(children: .combine)
                    if line.id == ChainVerify.chainId { verification }
                }
            }
            .settingsPlate()
            DSFootnote("Your own node sees your address, even over Tor.")
                .padding(.horizontal, DSThreadBubble.padH)
        }
        .task { OwnNodeModel.shared.load() }
    }

    /// Under Ethereum: its last read checked against the beacon chain, or why not.
    @ViewBuilder private var verification: some View {
        if ChainVerifyStore.available, let said = ChainVerify.words(ChainVerifyModel.shared.state) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                Text(verbatim: said.label).dsText(.label15).foregroundStyle(DS.textSecondary)
                Spacer(minLength: DS.Space.s2)
                Text(verbatim: said.text).dsText(.label15)
                    .foregroundStyle(said.ok ? DS.confirmInk : DS.attentionInk)
                    .multilineTextAlignment(.trailing)
            }
            .padding(.horizontal, DSThreadBubble.padH)
            .padding(.bottom, DS.Space.s2)
        }
    }
}

// MARK: - Data

private struct SettingsData: View {
    let go: (SettingsAsk, String) -> Void
    let say: (String) -> Void
    @Environment(\.modelContext) private var modelContext
    @AppStorage("icloud.sync") private var icloudSync = false
    @State private var importing = false

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            VStack(alignment: .leading, spacing: 0) {
                AccountLine(label: String(localized: "iCloud sync")) {
                    AccountOnOff(on: icloudSync) { on in
                        icloudSync = on
                        AccountDetailSheet.syncTurned(on)
                    }
                    .accessibilityLabel(Text("iCloud sync"))
                }
                .settingsLine()
                if let note {
                    Text(verbatim: note.words).dsText(.label15).foregroundStyle(note.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, DSThreadBubble.padH)
                        .padding(.bottom, DS.Space.s2)
                }
                SettingsLine(name: String(localized: "Export")) { go(.export, SettingsAsk.export.words) }
                SettingsLine(name: String(localized: "Import"), opens: false) { importing = true }
                SettingsLine(name: String(localized: "Delete"), ink: DS.destructiveInk) { go(.delete, SettingsAsk.delete.words) }
            }
            .settingsPlate()
            // An end-to-end claim needs Advanced Data Protection (prd §277).
            if icloudSync {
                DSFootnote("End-to-end only with Advanced Data Protection.")
                    .padding(.horizontal, DSThreadBubble.padH)
            }
        }
        // The export's other half: the file comes back in whole (dedupe by id).
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            Task { say(await AccountDetailSheet.importThings(from: url, context: modelContext)) }
        }
    }

    /// What the mirror last did, never the switch's own intent; and, while it
    /// is off because the guard turned it off, that (prd §607).
    private var note: (words: String, ink: Color)? {
        if !icloudSync {
            return SharedStore.syncDisabledByGuard
                ? (CloudSyncReading.guardNotice(deviceName: DS.device), DS.destructiveInk) : nil
        }
        let line = CloudSyncStatus.line(engaged: SharedStore.cloudSyncActive, wantsSync: icloudSync,
                                        deviceName: DS.device, macIdiom: ProcessInfo.processInfo.isMacCatalystApp)
        guard CloudSyncStatus.hasLiveError else { return (line, DS.textSecondary) }
        return ([line, CloudSyncStatus.lastError].compactMap { $0 }.joined(separator: "\n"), DS.destructiveInk)
    }
}

/// Everything, or the address book alone (prd §1611): two shares, each ending
/// in the system's own sheet.
private struct SettingsExport: View {
    @Environment(\.modelContext) private var modelContext
    @State private var everything: URL?
    @State private var addresses: URL?
    @State private var things = 0
    @State private var names = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let everything {
                share(everything, String(localized: "Everything"),
                      Text(verbatim: things.formatted(.number.grouping(.automatic))))
            }
            if let addresses { share(addresses, String(localized: "The address book"), Text("\(names) names")) }
        }
        .settingsPlate()
        .onAppear {
            things = (try? modelContext.fetchCount(FetchDescriptor<Thing>())) ?? 0
            names = AddressBook.shared.exportPayload().count
            everything = AccountDetailSheet.buildExport(modelContext)
            addresses = AccountDetailSheet.buildAddressBookExport()
        }
        // A copy of the corpus never outlives the step that offered it.
        .onDisappear { AccountDetailSheet.removeExports() }
    }

    private func share(_ url: URL, _ name: String, _ says: Text) -> some View {
        ShareLink(item: url) { SettingsLineLabel(name: name, says: says) }
            .buttonStyle(RowPress())
            .simultaneousGesture(TapGesture().onEnded { DSHaptic.tap() })
    }
}

private struct SettingsDelete: View {
    let go: (SettingsAsk, String) -> Void
    @Environment(\.modelContext) private var modelContext
    @Environment(BridgeStore.self) private var store
    @State private var things = 0
    @State private var signer = false

    var body: some View {
        let access = AccountDetailSheet.accessCount(store)
        VStack(alignment: .leading, spacing: 0) {
            line(.things, Text(verbatim: things.formatted(.number.grouping(.automatic))))
            line(.access, access > 0 ? Text("\(access) apps") : nil)
            // Only when there is one (prd §425): deleted by mistake, it takes
            // somebody else's transaction to put right.
            if signer { line(.signer, Text("Safe co-signer")) }
        }
        .settingsPlate()
        .onAppear {
            things = (try? modelContext.fetchCount(FetchDescriptor<Thing>())) ?? 0
            signer = WalletHere.isOn && SafeSigner.hasAnyKey
        }
    }

    private func line(_ wipe: SettingsWipe, _ says: Text?) -> some View {
        SettingsLine(name: wipe.word, says: says, ink: DS.destructiveInk) { go(.wipe(wipe), wipe.word) }
    }
}

/// The last question before a wipe: do it, or keep it.
private struct SettingsWipeAsk: View {
    let wipe: SettingsWipe
    let settle: (String, String, SettingsAsk) -> Void
    let say: (String) -> Void
    @Environment(\.modelContext) private var modelContext
    @Environment(BridgeStore.self) private var store

    var body: some View {
        VStack(alignment: .trailing, spacing: DS.Space.s2) {
            HomeAddReply(words: wipe.verb, ink: DS.destructiveInk, act: run)
            let keep = wipe == .things ? String(localized: "Keep them") : String(localized: "Keep it")
            HomeAddReply(words: keep) {
                settle(keep, String(localized: "Nothing was deleted"), .data)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private func run() {
        switch wipe {
        case .things:
            settle(wipe.verb, String(localized: "Deleting…"), .data)
            AccountDetailSheet.deleteEverything(modelContext) { say($0) }
        case .access:
            settle(wipe.verb, AccountDetailSheet.deleteAccess(store), .data)
        case .signer:
            settle(wipe.verb, AccountDetailSheet.deleteSigner(), .data)
        }
    }
}

// MARK: - App

private struct SettingsApp: View {
    let go: (SettingsAsk, String) -> Void
    let read: (SettingsRead) -> Void
    @Environment(\.openURL) private var openURL
    @Environment(ShellChrome.self) private var chrome
    @AppStorage(AskModel.enabledKey) private var appleIntelligence = false
    /// Mirrored: `Notifications.settings` is not observable.
    @State private var notify = Notifications.settings
    @State private var refused = false
    @State private var newer: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsLine(name: String(localized: "Language"), says: Text(LocalizedStringKey(LanguageStore.shared.summary))) {
                go(.language, SettingsAsk.language.words)
            }
            AccountLine(label: String(localized: "Notifications")) {
                AccountOnOff(on: notify.anyOn) { on in
                    // One switch over both kinds (owner, 2026-12-19).
                    notify.off = on ? [] : Set(Notifications.Settings.switches)
                    Notifications.settings = notify
                    Task { await WalletBackgroundRefresh.runNotifySweep() }
                }
                .accessibilityLabel(Text("Notifications"))
            }
            .settingsLine()
            // On here and off in iOS: nothing arrives, so it says where to go.
            if refused, notify.anyOn {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    Text("Off in \(DS.settingsAppName)").dsText(.label15).foregroundStyle(DS.attentionInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, DSThreadBubble.padH)
                        .padding(.bottom, DS.Space.s2)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
            }
            AccountLine(label: String(localized: "Theme")) {
                AccountSwitch(words: (String(localized: "Dark"), String(localized: "Light")),
                              second: ThemeStore.shared.isLight) { light in
                    withAnimation(DS.Motion.standard) { ThemeStore.shared.isLight = light }
                }
            }
            .settingsLine()
            // Only where it can answer (`AskModel.cloudAvailable`, prd §833).
            if AskModel.cloudAvailable {
                AccountLine(label: "Apple Intelligence") {
                    AccountOnOff(on: appleIntelligence) { appleIntelligence = $0 }
                        .accessibilityLabel(Text(verbatim: "Apple Intelligence"))
                }
                .settingsLine()
            }
            // The first screen's film again (owner, 2026-12-22). It plays on
            // the shell, so the thread is put away first.
            SettingsLine(name: String(localized: "Intro"), says: Text("Play"), opens: false) {
                chrome.homeAdding = nil
                chrome.introReplay = true
            }
            SettingsLine(name: String(localized: "Support"), opens: false, act: {
                if let url = URL(string: "mailto:privacy@casberi.app?subject=Casberi%20feedback") { openURL(url) }
            }) {
                Image(systemName: "arrow.up.right").dsGlyph(.subhead).foregroundStyle(DS.textTertiary)
                    .accessibilityHidden(true)
            }
            if let newer {
                SettingsLine(name: String(localized: "Update to \(newer)"), ink: DS.newInk, opens: false) {
                    openURL(StoreVersion.storeURL)
                }
            }
            // About was a step holding two doors and the version the plate
            // already says (owner, 2026-12-23): its doors stand where they
            // belong, Who sees what under Privacy.
            SettingsLine(name: String(localized: "Licenses"), says: Text(verbatim: "GPL 3")) { read(.licenses) }
        }
        .settingsPlate()
        .onAppear { newer = StoreVersion.cachedNewer() }
        .task { refused = Notifications.hasAsked ? await !Notifications.authorized() : false }
    }
}

/// Each in its own script; the pick switches the app on the spot.
private struct SettingsLanguage: View {
    @Bindable private var store = LanguageStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            row(String(localized: "System"), nil)
            ForEach(LanguageStore.supported) { row($0.endonym, $0.code) }
        }
        .settingsPlate()
    }

    private func row(_ name: String, _ code: String?) -> some View {
        let on = store.code == code
        return SettingsLine(name: name, opens: false, act: {
            withAnimation(DS.Motion.standard) { store.code = code }
        }) {
            Image(systemName: "checkmark").dsGlyph(.subhead, weight: .bold)
                .foregroundStyle(DS.pickInk)
                .opacity(on ? 1 : 0)
                .accessibilityHidden(true)
        }
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A page About opens, standing over the thread; a library's license is a
/// step inside it, and back is the list.
struct SettingsReadSheet: View {
    let page: SettingsRead
    @State private var library: String?

    var body: some View {
        switch page {
        case .reach: NetworkReachScreen(overThread: true)
        case .licenses:
            if let library {
                LicensePage(name: library) { self.library = nil }
            } else {
                AccountDetailSheet(detail: .licenses, openLibrary: { library = $0 })
            }
        }
    }
}
