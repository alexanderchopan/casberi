import SwiftUI
import UIKit

/// **EXPORT A PRIVATE KEY** — the way out without Casberi. One
/// sentence, one warning, then Create the key: the key is created in memory
/// (`YourAccountExport.create`), noted, and added as an owner on each network
/// with one Face ID each. It is shown only once that has landed somewhere, so
/// nobody holds a key that opens nothing; then once, behind a hold, with Copy,
/// a QR and the two steps that use it. Remove the key takes it off again.
///
/// Raised over whatever is on screen, as the Signer's sheet is: Security is a
/// row in a list, and a row carries no presentation of its own.
///
/// **ONE ACCOUNT PER PAGE (2026-12-08):** Export keys lists the accounts
/// (`MoveSecurity`), so the page is handed the one it reveals and picks
/// nothing: the Safe's key, the Aztec account's keys, or Railgun's 24 words.
struct MoveExportKey: View {
    let account: String
    let networks: [YourAccountOp.Network]
    /// Security reads the chain again when the page closes.
    let onClose: @MainActor () -> Void
    let close: @MainActor () -> Void
    /// The swipe off while the key exists nowhere else (UIKit's spelling,
    /// because the page is a hosting controller's).
    let holdOpen: @MainActor (Bool) -> Void

    enum Stage: Equatable {
        case intro
        case creating
        case shown(YourAccountExport.Key, on: [String], failed: [String])
        /// The Aztec account's keys, shown once.
        case aztecShown(AztecKeys)
        /// Railgun's recovery phrase, word by word.
        case phraseShown([String])
        case refused(String)
    }

    /// What another Aztec wallet needs to open the same account.
    struct AztecKeys: Equatable {
        let secretKey: String
        let signingKey: String
        let salt: String
        /// The words a copy carries, labelled, one per line.
        var text: String { "Secret key: \(secretKey)\nSigning key: \(signingKey)\nSalt: \(salt)\nAccount: Schnorr" }
    }

    /// Which account's key the page reveals.
    enum Which { case safe, aztec, railgun }
    let which: Which
    @State private var stage: Stage
    @State private var revealed = false
    @State private var asQR = false
    @State private var copied = false
    @State private var removing = false
    /// Railgun's phrases, the current wallet's first; more than one only on
    /// a phone that opened a wallet under a second root.
    @State private var phrases: [[String]] = []
    @State private var phraseAt = 0
    /// The network the key is going on and its step ("Ethereum · Confirm
    /// with Face ID"); nil once every network has answered.
    @State private var adding: String?

    init(account: String, networks: [YourAccountOp.Network], which: Which = .safe, stage: Stage = .intro,
         onClose: @escaping @MainActor () -> Void, close: @escaping @MainActor () -> Void,
         holdOpen: @escaping @MainActor (Bool) -> Void = { _ in }) {
        self.account = account
        self.networks = networks
        self.which = which
        self.onClose = onClose
        self.close = close
        self.holdOpen = holdOpen
        _stage = State(initialValue: stage)
    }

    private var title: String {
        switch stage {
        case .shown, .aztecShown: String(localized: "Your private key")
        case .phraseShown: String(localized: "Your 24 words")
        default: which == .railgun ? String(localized: "Recovery phrase") : String(localized: "Private key")
        }
    }

    var body: some View { secretBody.modifier(ShowsSecret()) }

    @ViewBuilder private var secretBody: some View {
        DSTray(title: title, height: 640, detents: [.large]) {
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                switch stage {
                case .intro, .creating, .refused: intro
                case let .shown(key, on, failed): reveal(key, on: on, failed: failed)
                case let .aztecShown(keys): revealAztec(keys)
                case let .phraseShown(words): revealPhrase(words)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { foot }
        // DSTray's `presentationBackground` reaches only a SwiftUI
        // presentation; a hosting controller's sheet takes it from here.
        .background(DS.surfaceSheet.ignoresSafeArea())
        // The key exists nowhere else: a swipe must not lose it. "I saved it"
        // and "Remove the key" are the way out (way-back-audit's ALLOWED).
        .onChange(of: stage, initial: true) { _, now in
            switch now {
            case .shown, .aztecShown: holdOpen(true)
            default: holdOpen(now == .creating)
            }
        }
        .onDisappear { onClose() }
    }

    // MARK: - Create

    @ViewBuilder private var intro: some View {
        MoveFlow {
            switch which {
            case .safe: MoveWord(String(localized: "A key that opens your Safe in another wallet."))
            case .aztec: MoveWord(String(localized: "A key that opens your Aztec account in another wallet."))
            case .railgun: MoveWord(String(localized: "24 words that open your Railgun balance in another wallet."))
            }
        }
        // Only the Safe's key is made new and gone once the page closes.
        if which == .safe {
            Text("You'll see it once.")
                .dsText(.body20).foregroundStyle(DS.textSecondary)
        }
        Text(verbatim: where_)
            .dsText(.subhead15).foregroundStyle(DS.textSecondary)
        if stage == .creating, let adding {
            Text(verbatim: adding)
                .dsText(.subhead15).foregroundStyle(DS.textSecondary)
                .contentTransition(.opacity)
        }
        if case let .refused(words) = stage {
            Text(verbatim: words)
                .dsText(.body20).foregroundStyle(DS.attentionInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Where the key opens the account.
    private var where_: String {
        switch which {
        case .safe: networks.map(\.name).formatted(.list(type: .and))
        case .aztec: String(localized: "Aztec")
        case .railgun: String(localized: "Ethereum")
        }
    }

    // MARK: - Shown once

    @ViewBuilder private func reveal(_ key: YourAccountExport.Key, on: [String], failed: [String]) -> some View {
        Text(verbatim: String(localized: "On \(on.formatted(.list(type: .and)))"))
            .dsText(.subhead15).foregroundStyle(DS.textSecondary)
        if !failed.isEmpty {
            Text(verbatim: failed.joined(separator: " · "))
                .dsText(.subhead15).foregroundStyle(DS.attentionInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        if let adding {
            Text(verbatim: adding)
                .dsText(.subhead15).foregroundStyle(DS.textSecondary)
                .contentTransition(.opacity)
        }
        keyWell(key)
        HStack(spacing: DS.Space.s4) {
            tile(copied ? "checkmark" : "doc.on.doc", copied ? String(localized: "Copied") : String(localized: "Copy")) {
                DSPasteboard.copySensitive(key.hex)
                withAnimation(DS.Motion.standard) { copied = true }
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.2))
                    withAnimation(DS.Motion.standard) { copied = false }
                }
            }
            tile(asQR ? "textformat" : "qrcode", asQR ? String(localized: "Text") : String(localized: "QR")) {
                withAnimation(DS.Motion.standard) { asQR.toggle() }
            }
        }
        step(1, String(localized: "Import it into any wallet"), String(localized: "As a private key. It shows empty; that's expected."))
        step(2, String(localized: "Open app.safe.global with that wallet"), String(localized: "Your account and your money are there."))
    }

    /// The Aztec account's keys, once: held to show, copied together.
    @ViewBuilder private func revealAztec(_ keys: AztecKeys) -> some View {
        Text("Aztec").dsText(.subhead15).foregroundStyle(DS.textSecondary)
        hiddenWell(label: String(localized: "Your Aztec keys, hidden")) {
            Text(verbatim: keys.text)
                .dsText(.mono15)
                .foregroundStyle(DS.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        tile(copied ? "checkmark" : "doc.on.doc", copied ? String(localized: "Copied") : String(localized: "Copy")) {
            DSPasteboard.copySensitive(keys.text)
            withAnimation(DS.Motion.standard) { copied = true }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.2))
                withAnimation(DS.Motion.standard) { copied = false }
            }
        }
        step(1, String(localized: "Import it into an Aztec wallet"), String(localized: "As a Schnorr account: the secret key, the signing key, salt 0."))
    }

    /// Railgun's 24 words, numbered, three columns of eight so the page fits
    /// the shortest phone: held to show, copied as one line, the form a
    /// wallet's import field takes.
    @ViewBuilder private func revealPhrase(_ words: [String]) -> some View {
        Text(verbatim: phrases.count > 1
             ? String(localized: "Ethereum") + " · " + String(localized: "\(phraseAt + 1) of \(phrases.count)")
             : String(localized: "Ethereum"))
            .dsText(.subhead15).foregroundStyle(DS.textSecondary)
        hiddenWell(label: String(localized: "Your recovery phrase, hidden")) {
            let third = (words.count + 2) / 3
            HStack(alignment: .top, spacing: DS.Space.s2) {
                phraseColumn(words, 0..<min(third, words.count))
                phraseColumn(words, min(third, words.count)..<min(third * 2, words.count))
                phraseColumn(words, min(third * 2, words.count)..<words.count)
            }
        }
        HStack(spacing: DS.Space.s4) {
            tile(copied ? "checkmark" : "doc.on.doc", copied ? String(localized: "Copied") : String(localized: "Copy")) {
                DSPasteboard.copySensitive(words.joined(separator: " "))
                withAnimation(DS.Motion.standard) { copied = true }
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.2))
                    withAnimation(DS.Motion.standard) { copied = false }
                }
            }
            // A second wallet's words, where this phone opened one.
            if phrases.count > 1 {
                tile("arrow.right", String(localized: "Next")) {
                    phraseAt = (phraseAt + 1) % phrases.count
                    withAnimation(DS.Motion.standard) { revealed = false; stage = .phraseShown(phrases[phraseAt]) }
                }
            }
        }
        step(1, String(localized: "Import it into a Railgun wallet"), String(localized: "As a recovery phrase."))
        step(2, String(localized: "Your Railgun balance is there"), String(localized: "The wallet reads Railgun again first; that takes a while."))
    }

    private func phraseColumn(_ words: [String], _ range: Range<Int>) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            ForEach(Array(range), id: \.self) { i in
                HStack(alignment: .firstTextBaseline, spacing: DS.Space.s1) {
                    Text(verbatim: "\(i + 1)").dsText(.subhead15).foregroundStyle(DS.textSecondary)
                        .monospacedDigit()
                        .frame(width: 18, alignment: .leading)
                    Text(verbatim: words[i]).dsText(.label15).foregroundStyle(DS.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Blurred until held: the key is on screen only while a finger is.
    private func keyWell(_ key: YourAccountExport.Key) -> some View {
        hiddenWell(label: String(localized: "Your private key, hidden")) {
            if asQR, let code = SignerRequestSheet.code(key.hex) {
                Image(uiImage: code)
                    .interpolation(.none).resizable().scaledToFit()
                    .frame(maxWidth: 200)
                    .padding(DS.Space.s3)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: DS.Radius.widget))
            } else {
                Text(verbatim: key.grouped)
                    .dsText(.mono20)
                    .foregroundStyle(DS.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The one well every secret stands in: blurred under "Hold to show",
    /// clear only while a finger holds it.
    private func hiddenWell<Secret: View>(label: String, @ViewBuilder _ secret: () -> Secret) -> some View {
        ZStack {
            Group { secret() }
                .blur(radius: revealed ? 0 : 12)
                .accessibilityHidden(!revealed)
            if !revealed {
                VStack(spacing: DS.Space.s1) {
                    Image(systemName: "eye").dsGlyph(.title).foregroundStyle(DS.textPrimary)
                    Text("Hold to show").dsText(.heading20).foregroundStyle(DS.textPrimary)
                    Text("Nobody nearby?").dsText(.subhead15).foregroundStyle(DS.textSecondary)
                }
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 140)
        .padding(DS.Space.s4)
        .background(DS.fillFaint, in: RoundedRectangle(cornerRadius: DS.Radius.widget))
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 60, maximumDistance: 60, perform: {}, onPressingChanged: { pressing in
            withAnimation(DS.Motion.standard) { revealed = pressing }
        })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityAction(named: Text("Show")) { withAnimation(DS.Motion.standard) { revealed.toggle() } }
    }

    private func tile(_ glyph: String, _ word: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            VStack(spacing: DS.Space.s1) {
                Image(systemName: glyph).dsGlyph(.title).foregroundStyle(DS.moveInk)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 36, height: 36)
                Text(verbatim: word).dsText(.subhead15).foregroundStyle(DS.textPrimary)
            }
            .frame(minWidth: 64, minHeight: DS.Hit.min)
        }
        .buttonStyle(PressSpring())
    }

    private func step(_ n: Int, _ title: String, _ line: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s3) {
            Text(verbatim: "\(n)").dsText(.heading20).foregroundStyle(DS.textSecondary)
                .monospacedDigit()
                .frame(width: 16, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).dsText(.body20).foregroundStyle(DS.textPrimary)
                Text(verbatim: line).dsText(.subhead15).foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - The foot (the keys walk's: a grey word, the verb in the white pill)

    private var foot: some View {
        HStack {
            if case .aztecShown = stage {
                Spacer(minLength: DS.Space.s3)
                verb(String(localized: "I saved it"), enabled: true) { close() }
            } else if case .phraseShown = stage {
                Spacer(minLength: DS.Space.s3)
                verb(String(localized: "I saved it"), enabled: true) { close() }
            } else if case let .shown(key, on, _) = stage {
                Button { remove(key, from: on) } label: {
                    Text(removing ? String(localized: "Removing…") : String(localized: "Remove the key"))
                        .dsText(.heading20).foregroundStyle(DS.textSecondary).frame(minHeight: 48)
                }
                .buttonStyle(RowPress())
                // Not while the key is still going on the networks after.
                .disabled(removing || adding != nil)
                Spacer(minLength: DS.Space.s3)
                verb(String(localized: "I saved it"), enabled: !removing) { close() }
            } else {
                Spacer(minLength: DS.Space.s3)
                verb(stage == .creating ? String(localized: "Revealing…")
                     : which == .railgun ? String(localized: "Reveal phrase") : String(localized: "Reveal key"),
                     enabled: stage != .creating && (which != .safe || !networks.isEmpty)) {
                    switch which {
                    case .safe: create()
                    case .aztec: revealAztecKeys()
                    case .railgun: revealRailgunPhrase()
                    }
                }
            }
        }
        .padding(.horizontal, DSRoomChassis.leadInset - DS.Space.s4)
        .padding(.bottom, DS.Space.s2)
        .background(DS.surfaceSheet)
    }

    /// The tray ends on the thread's pill. A verb that cannot act yet stands
    /// down; while the key is being revealed its word stays, in grey, so the
    /// page never reads as hung.
    @ViewBuilder private func verb(_ word: String, enabled: Bool, _ act: @escaping () -> Void) -> some View {
        if enabled {
            DSAskButton(word: word, action: act)
        } else if stage == .creating {
            Text(verbatim: word)
                .dsText(.heading20).foregroundStyle(DS.textSecondary)
                .frame(minHeight: DS.Hit.min)
        }
    }

    // MARK: - Acting

    /// Face ID and the co-signer, then the engine hands the keys over once.
    private func revealAztecKeys() {
        withAnimation(DS.Motion.standard) { stage = .creating }
        Task {
            do {
                try await PrivateRootKey.unlock(reason: String(localized: "Reveal your Aztec account's key"))
                try await AztecCoSign.approve(String(localized: "Reveal your Aztec account's private key"))
                guard let out = try await AztecEngine.shared.call("exportKeys") as? [String: Any],
                      let secret = out["secretKey"] as? String, let signing = out["signingKey"] as? String else {
                    throw AztecCoSign.Failure(message: String(localized: "Your Aztec account did not answer"))
                }
                withAnimation(DS.Motion.standard) {
                    stage = .aztecShown(AztecKeys(secretKey: secret, signingKey: signing, salt: out["salt"] as? String ?? "0x0"))
                }
            } catch {
                withAnimation(DS.Motion.standard) { stage = .refused(AztecEngine.words(error)) }
            }
        }
    }

    /// The device owner, then the words the wallet is opened with.
    private func revealRailgunPhrase() {
        withAnimation(DS.Motion.standard) { stage = .creating }
        Task {
            do {
                let all = try await RailgunPocket.exportPhrases(reason: String(localized: "Reveal your Railgun recovery phrase"))
                guard let words = all.first else { throw RailgunPocket.Failure.noRoot }
                phrases = all
                phraseAt = 0
                withAnimation(DS.Motion.standard) { stage = .phraseShown(words) }
            } catch PrivateRootKey.Failure.refused {
                // Face ID turned away: back to the page, nothing to say.
                withAnimation(DS.Motion.standard) { stage = .intro }
            } catch {
                withAnimation(DS.Motion.standard) {
                    stage = .refused(String(localized: "Your Railgun wallet's key is not on this \(ThisDevice.name)"))
                }
            }
        }
    }

    private func create() {
        guard stage != .creating else { return }
        let key: YourAccountExport.Key
        do { key = try YourAccountExport.create() } catch {
            stage = .refused(String(localized: "Couldn't create a key on this \(ThisDevice.name)"))
            return
        }
        YourAccountExport.note(key.address, for: account)
        withAnimation(DS.Motion.standard) { stage = .creating }
        Task {
            var on: [String] = []
            var failed: [String] = []
            // Sent and not yet seen: it may still land.
            var maybeOn = false
            for net in networks {
                adding = String(localized: "\(net.name) · \(FeedScreen.stageWord(.preparing))")
                do {
                    let sent = try await YourAccountChain.addOutsideKey(
                        key.address, on: net, reason: String(localized: "Add a private key to your account on \(net.name)")) { s in
                        await MainActor.run { adding = String(localized: "\(net.name) · \(FeedScreen.stageWord(s))") }
                    }
                    if case .pending = sent.outcome {
                        maybeOn = true
                        failed.append(String(localized: "\(net.name): sent, not yet seen"))
                    } else { on.append(net.name) }
                } catch let failure as YourAccountChain.Failure {
                    failed.append(MoveRecovery.worded(failure.message, on: net))
                } catch {
                    failed.append(String(localized: "\(net.name): not sent"))
                }
                // **SHOWN ONCE IT OPENS THE ACCOUNT SOMEWHERE (the Export rule,
                // item 3), not after every network.** Each network is a Face
                // ID, a send and up to two minutes to land, one after another:
                // the page said "Revealing…" for minutes and read as hung. The
                // networks after are added under the key, their step said.
                guard !on.isEmpty else { continue }
                if case .shown = stage {} else { DSHaptic.success() }
                withAnimation(DS.Motion.standard) { stage = .shown(key, on: on, failed: failed) }
            }
            adding = nil
            // Nowhere: the key opens nothing, so it is never shown. Its address
            // stays noted while a send may still land, so a key that lands
            // late is never read as a Signer.
            guard !on.isEmpty else {
                if !maybeOn { YourAccountExport.forget(key.address, for: account) }
                withAnimation(DS.Motion.standard) { stage = .refused(failed.joined(separator: " · ")) }
                return
            }
            // "I saved it" may have closed the page before the last network
            // landed: Security reads the chain again.
            onClose()
        }
    }

    /// Off every network it went on; the page closes once it is.
    private func remove(_ key: YourAccountExport.Key, from on: [String]) {
        guard !removing, adding == nil else { return }
        removing = true
        Task {
            let failed = await Self.remove(key.address, account: account,
                                           from: networks.filter { on.contains($0.name) })
            removing = false
            if failed.isEmpty { close() } else {
                withAnimation(DS.Motion.standard) {
                    if case let .shown(key, on, _) = stage { stage = .shown(key, on: on, failed: failed) }
                }
            }
        }
    }

    /// Shared with Security's Remove: the failures, worded per network; the
    /// record is forgotten only once the key is off everywhere.
    static func remove(_ address: String, account: String, from networks: [YourAccountOp.Network]) async -> [String] {
        var failed: [String] = []
        for net in networks {
            do {
                let sent = try await YourAccountChain.removeOwnerKey(
                    address, on: net, reason: String(localized: "Remove \(YourAccount.short(address)) from your account on \(net.name)")) { _ in }
                if case .pending = sent.outcome { failed.append(String(localized: "\(net.name): sent, not yet seen")) }
            } catch let failure as YourAccountChain.Failure {
                failed.append(MoveRecovery.worded(failure.message, on: net))
            } catch {
                failed.append(String(localized: "\(net.name): not removed"))
            }
        }
        if failed.isEmpty { YourAccountExport.forget(address, for: account) }
        return failed
    }

    // MARK: - Raising it

    @MainActor
    final class Handle {
        var close: @MainActor () -> Void = {}
        var holdOpen: @MainActor (Bool) -> Void = { _ in }
    }

    /// Over whatever is on screen; the returned closure takes it down.
    @MainActor
    static func present(account: String, networks: [YourAccountOp.Network], which: Which = .safe,
                        stage: Stage = .intro, onClose: @escaping @MainActor () -> Void) {
        let handle = Handle()
        let host = UIHostingController(rootView: MoveExportKey(account: account, networks: networks, which: which, stage: stage,
                                                               onClose: onClose, close: { handle.close() },
                                                               holdOpen: { handle.holdOpen($0) }))
        host.view.backgroundColor = UIColor(DS.surfaceSheet)
        if let sheet = host.sheetPresentationController {
            sheet.detents = [.large()]
            sheet.prefersGrabberVisible = false
        }
        handle.close = { [weak host] in host?.dismiss(animated: true) }
        handle.holdOpen = { [weak host] in host?.isModalInPresentation = $0 }
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        top?.present(host, animated: true)
    }
}
