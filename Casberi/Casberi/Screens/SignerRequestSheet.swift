import CoreImage.CIFilterBuiltins
import os
import SwiftUI
import UIKit

/// **The Signer is asked.** An operation that needs both
/// keys shows its WalletConnect link here: a code to scan with the Signer's
/// wallet on another device, a door into whichever wallet on this one takes
/// the link (user: "it can be open wallet … i just signed in rainbow each
/// time today"), the link to paste into any other. It closes itself when the
/// answer comes.
///
/// **IT CAN BE LEFT (user: "when there is a failed send b/c my
/// other wallet didn't sign, the screen is frozen in casberi").** Cancel, or
/// pulling the sheet down, stops the ask at once; a wallet that turns the
/// connection down ends it too.
///
/// **ONE PAGE, TWO SIGNATURES.** A co-signer paired before was asked on a page
/// of its own, words and four grey keys, and nobody knew it for the same ask.
/// Now every ask opens on what is being signed, then the two who sign it: you,
/// done, and your co-signer's wallet, waiting. That is why another app is
/// about to open. Your other wallets stand under it by their icons, and a tap
/// asks that one instead.
struct SignerRequestSheet: View {
    let ask: SignerAsk
    private var signer: String? { ask.signer }
    @State private var copiedInstead = false
    /// The code is up: a wallet on another device is being paired.
    @State private var showsCode = false
    /// The wallets on this phone with their own link, asked once.
    @State private var installed: [SignerSwitch.Wallet] = []
    @Environment(\.dynamicTypeSize) private var typeSize
    /// A phone cannot scan its own screen (user: "it's only relevant if you
    /// had another phone"): there the wallets on this phone lead and the code
    /// is asked for; an iPad leads with the code.
    private let onPhone = UIDevice.current.userInterfaceIdiom == .phone

    var body: some View {
        DSTray(title: "", height: onPhone ? 420 : 600, detents: [.large], titled: false) {
            VStack(alignment: .leading, spacing: DS.Space.s4) {
                ScrollView {
                    VStack(alignment: .leading, spacing: DS.Space.s6) {
                        head
                        if !ask.reads, ask.keySigned || ask.wallet != nil || ask.kept { signatures }
                        if !ask.kept, ask.link == nil { gettingLink }
                        if !wallets.isEmpty || codeAsked { others }
                        if let url = ask.link, codeShown { pairing(url) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, DS.Space.s3)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                foot
            }
        }
        .onAppear { installed = Self.installedWallets() }
        .onDisappear { ask.dismissed() }
    }

    // MARK: What is being signed

    @ViewBuilder private var head: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            if let figure = ask.about?.figure {
                Text(verbatim: figure).dsText(.price64).foregroundStyle(DS.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.5)
            } else {
                Text(verbatim: ask.title ?? ask.about?.words
                     ?? (signer == nil ? String(localized: "Your co-signer") : String(localized: "Your co-signer signs too")))
                    .dsText(.heading28).foregroundStyle(DS.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(verbatim: says).dsText(.body20).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var says: String {
        if ask.reads { return String(localized: "Casberi sees the address and can't move anything.") }
        if ask.keySigned {
            if let to = ask.about?.to { return String(localized: "to \(to), once both have signed") }
            return String(localized: "Needs both signatures")
        }
        if let signer {
            let tail = AddressTail.short(signer, wholeUpTo: 4)
            return onPhone || ask.kept ? String(localized: "Approve in the wallet holding \(tail).")
                                       : String(localized: "Scan with \(tail) in its wallet, then approve.")
        }
        if ask.kept { return String(localized: "Approve in your wallet.") }
        return onPhone ? String(localized: "Approve twice in the wallet you want: connect, then sign.")
                       : String(localized: "Scan, then approve twice: connect, then sign.")
    }

    // MARK: Who signs it

    /// You and your co-signer side by side; one over the other at the largest
    /// type. Yours only where your key has signed, never drawn as if it had.
    private var signatures: some View {
        let across = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: DS.Space.s2))
                                                  : AnyLayout(HStackLayout(spacing: DS.Space.s2))
        return across {
            if ask.keySigned {
                card(name: String(localized: "You"), state: String(localized: "Signed"), stateInk: DS.confirmInk) {
                    Image(systemName: "faceid").dsGlyph(.hero).foregroundStyle(DS.textPrimary)
                }
                .accessibilityElement(children: .combine)
            }
            if let open = openAsked {
                Button { DSHaptic.tap(); open() } label: { theirs }.buttonStyle(PressSpring())
                    .accessibilityHint(Text("Open \(theirName)"))
            } else {
                theirs.accessibilityElement(children: .combine)
            }
        }
    }

    private var theirName: String { ask.wallet?.name ?? String(localized: "Co-signer") }

    @ViewBuilder private var theirs: some View {
        let asked = ask.kept || ask.wallet != nil
        card(name: theirName,
             state: asked ? String(localized: "Waiting") : String(localized: "Not asked yet"),
             stateInk: asked ? DS.attentionInk : DS.textSecondary) {
            if let wallet = ask.wallet {
                icon(wallet, DS.Mark.hero)
            } else {
                Image(systemName: "wallet.bifold").dsGlyph(.hero).foregroundStyle(DS.textPrimary)
            }
        }
    }

    /// A signer's card. The sheet is a card's grey, so it stands a step lighter.
    private func card(name: String, state: String, stateInk: Color,
                      @ViewBuilder mark: () -> some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            mark().frame(height: DS.Mark.hero)
            Spacer(minLength: DS.Space.s6)
            Text(verbatim: name).dsText(.heading24).foregroundStyle(DS.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(verbatim: state).dsText(.body20).foregroundStyle(stateInk)
                .contentTransition(.opacity)
        }
        .frame(maxWidth: .infinity, minHeight: Self.cardHeight, alignment: .leading)
        .padding(DS.Space.s4)
        .background(DSBubble.lifted, in: shape)
        .cardEdge(shape, brand: true)
        .contentShape(shape)
    }

    private static let cardHeight: CGFloat = 176

    // MARK: Another wallet

    /// The wallets on the page besides the one asked: every one of yours on
    /// this phone. A send an app asked for stays with the wallet it went to
    /// (`SignerRequestSheet.sends`), so once asked none is offered there.
    private var wallets: [SignerSwitch.Wallet] {
        guard !ask.kept || ask.canSwitch else { return [] }
        var out: [SignerSwitch.Wallet] = []
        for w in installed where w.name != ask.wallet?.name && !out.contains(where: { $0.name == w.name }) { out.append(w) }
        return out
    }

    /// Whether a code can be asked for: a link to draw, or an ask that can
    /// let its wallet go and get one.
    private var codeAsked: Bool { !codeShown && (ask.link != nil || ask.kept && ask.canSwitch) }

    /// The code stands on the page: asked for, on an iPad, or because no
    /// wallet of the list is on this phone to choose.
    private var codeShown: Bool { ask.link != nil && (showsCode || !onPhone || wallets.isEmpty && ask.wallet == nil) }

    private var others: some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            Text(ask.kept || ask.wallet != nil ? "Sign with another wallet" : "Choose a wallet")
                .dsText(.heading20).foregroundStyle(DS.textPrimary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 132 : 72), spacing: DS.Space.s2)],
                      alignment: .leading, spacing: DS.Space.s4) {
                ForEach(wallets, id: \.name) { wallet in
                    tile(wallet.name) { pick(wallet) } mark: { icon(wallet, DS.Mark.tile) }
                }
                if codeAsked {
                    tile(String(localized: "QR code")) {
                        withAnimation(DS.Motion.standard) { showsCode = true }
                        if ask.kept { ask.useAnother() }
                    } mark: {
                        Image(systemName: "qrcode").dsGlyph(.title).foregroundStyle(DS.textPrimary)
                            .frame(width: DS.Mark.tile, height: DS.Mark.tile)
                            .background(KeyFace.grey, in: RoundedRectangle(cornerRadius: DS.Radius.appIcon(DS.Mark.tile), style: .continuous))
                    }
                }
            }
        }
    }

    private func tile(_ name: String, _ act: @escaping () -> Void, @ViewBuilder mark: () -> some View) -> some View {
        Button { DSHaptic.tap(); act() } label: {
            VStack(spacing: DS.Space.s2) {
                mark()
                Text(verbatim: name).dsText(.label15).foregroundStyle(DS.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressSpring())
    }

    private func icon(_ wallet: SignerSwitch.Wallet, _ side: CGFloat) -> some View {
        Image(wallet.mark).resizable().scaledToFill()
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.appIcon(side), style: .continuous))
            .accessibilityHidden(true)
    }

    /// A wallet's own link onto the pairing when there is one (the bare `wc:`
    /// link went to whichever app claims it, and no other could be picked),
    /// else the ask moves to it.
    private func pick(_ wallet: SignerSwitch.Wallet) {
        if let url = ask.link,
           let door = SignerSwitch.doors(pairing: url, installed: { installed.contains($0) }).first(where: { $0.wallet?.name == wallet.name }) {
            withAnimation(DS.Motion.standard) { ask.opened(wallet); showsCode = false }
            UIApplication.shared.open(door.url)
        } else {
            ask.open(wallet)
        }
    }

    // MARK: The foot

    /// What opens the wallet asked, nil when nothing here can: it is on
    /// another device, or none has been picked.
    private var openAsked: (() -> Void)? {
        if let wallet = ask.wallet {
            guard installed.contains(where: { $0.name == wallet.name }) else { return nil }
            return { ask.link == nil ? ask.open(wallet) : pick(wallet) }
        }
        // Opened, never asked `canOpenURL` first: a wallet's own scheme is not
        // one this app declares, so the answer would always be no.
        if ask.kept, let door = ask.door { return { UIApplication.shared.open(door) } }
        // No wallet of the list here: whichever claims WalletConnect's link.
        if let url = ask.link, wallets.isEmpty {
            return {
                if UIApplication.shared.canOpenURL(url) {
                    UIApplication.shared.open(url)
                } else {
                    DSPasteboard.copySensitive(url.absoluteString)
                    withAnimation(DS.Motion.standard) { copiedInstead = true }
                }
            }
        }
        return nil
    }

    /// Cancel, and the one act: the wallet asked, or the same question again
    /// once it has had time to answer.
    private var foot: some View {
        HStack(spacing: DS.Space.s4) {
            Button { DSHaptic.selection(); ask.cancel() } label: {
                Text("Cancel").dsText(.body20).foregroundStyle(DS.textSecondary)
                    .padding(.vertical, DS.Space.s4).padding(.trailing, DS.Space.s4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
            Spacer(minLength: 0)
            if ask.kept, ask.canAskAgain {
                DSAskButton(word: String(localized: "Ask again")) { ask.again() }
            } else if let open = openAsked {
                DSAskButton(word: ask.wallet.map { String(localized: "Open \($0.name)") } ?? String(localized: "Open wallet"), action: open)
            }
        }
    }

    /// Which of `SignerSwitch.wallets` this phone has. The Mac answers none,
    /// and takes the `wc:` door. DEBUG's `-signerWalletsInstalled
    /// "metamask,rainbow"` pretends, for the simulator, which has none.
    static func installedWallets() -> [SignerSwitch.Wallet] {
        #if DEBUG
        if let fake = UserDefaults.standard.string(forKey: "signerWalletsInstalled") {
            let schemes = Set(fake.split(separator: ",").map(String.init))
            return SignerSwitch.wallets.filter { schemes.contains($0.scheme) }
        }
        #endif
        return SignerSwitch.wallets.filter { w in
            URL(string: "\(w.scheme)://").map(UIApplication.shared.canOpenURL) ?? false
        }
    }

    /// The way in for a wallet on another device: the code, and the link to
    /// paste into any other.
    private func pairing(_ url: URL) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            if let code = Self.code(url.absoluteString) {
                if onPhone {
                    HStack(alignment: .center, spacing: DS.Space.s3) {
                        codeImage(code, side: 96)
                        VStack(alignment: .leading, spacing: DS.Space.s1) {
                            Text("Wallet on another phone?")
                                .dsText(.heading20)
                                .foregroundStyle(DS.textPrimary)
                            Text("Scan this with its camera.")
                                .dsText(.body20)
                                .foregroundStyle(DS.textSecondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    codeImage(code, side: 260).frame(maxWidth: .infinity)
                }
            }
            if copiedInstead {
                Text("No wallet opens it. Link copied: paste it in yours.")
                    .dsText(.body20).foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            DSCopyRow(value: url.absoluteString, label: "Copy link", sensitive: true)
        }
    }

    private var gettingLink: some View {
        HStack(spacing: DS.Space.s2) {
            DSSpinner()
            Text("Getting a link").dsText(.body20).foregroundStyle(DS.textSecondary)
        }
    }

    /// The code on white, which a camera needs around it to read it.
    private func codeImage(_ code: UIImage, side: CGFloat) -> some View {
        Image(uiImage: code)
            .interpolation(.none)
            .resizable()
            .scaledToFit()
            .frame(width: side, height: side)
            .padding(side < 160 ? DS.Space.s2 : DS.Space.s3)
            .background(Color.white, in: RoundedRectangle(cornerRadius: DS.Radius.card))
            .accessibilityLabel(Text("WalletConnect code"))
    }

    /// The link as a QR code, one pixel a module (scaled without smoothing).
    static func code(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage,
              let cg = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    /// The account's Signer asked through its own wallet: the sheet raised with the pairing link (or, paired before, the
    /// wallet's door), taken down when the wallet answers, refuses,
    /// the wait runs out or the person cancels. Every way it ends is said in
    /// words, never "Not sent" alone.
    static func coSigner(owner: String, chainId: Int) -> YourAccountChain.CoSigner {
        YourAccountChain.CoSigner(owner: owner) { _, typedData in
            do {
                return try await asking(signer: owner) { ask in
                    await ask.offerSwitch()
                    return try await YourAccountSignerLink.sign(typedData: typedData, signer: owner, chainId: chainId,
                                                                kept: { ask.ask(kept: $0) }, resend: ask.resends,
                                                                switching: ask.switches, show: { ask.pair($0, opening: owner) })
                }
            } catch {
                throw YourAccountChain.Failure(message: words(error))
            }
        }
    }

    /// One signature for an app by your co-signer (a site, Tacit, Shield):
    /// the same sheet and the same ways out as a send's, one call so none can
    /// leave one out. A SEND an app asks for is never offered to another
    /// wallet: the first may still send it.
    static func signs(_ title: String, method: String, params: [String], digest: [UInt8], signer: String) async throws -> [UInt8] {
        #if DEBUG && targetEnvironment(simulator)
        if MoneyRehearsal.isOn { return [UInt8](repeating: 0x5a, count: 64) + [27] }
        if TestCoSigner.isOn { return try TestCoSigner.sign(digest, as: signer) }
        #endif
        return try await asking(signer: signer, title: title) { ask in
            await ask.offerSwitch()
            return try await YourAccountSignerLink.signForApp(method: method, params: params, digest: digest, signer: signer,
                                                              resend: ask.resends, switching: ask.switches,
                                                              sent: { ask.ask(kept: $0) }, show: { ask.pair($0, opening: signer) })
        }
    }

    /// One send an app asked for, by your co-signer's own wallet.
    static func sends(_ title: String, tx: [String: String], signer: String) async throws -> String {
        try await asking(signer: signer, title: title) { ask in
            try await YourAccountSignerLink.sendForApp(tx: tx, signer: signer, resend: ask.resends,
                                                       sent: { ask.ask(kept: $0) }, show: { ask.pair($0, opening: signer) })
        }
    }

    /// How an ask of the Signer ended, when it did not sign.
    static func words(_ error: Error) -> String {
        if error is CancellationError { return String(localized: "Cancelled, so nothing was sent") }
        switch error as? YourAccountSignerLink.Failure {
        case .declined?, .refused?: return String(localized: "Your co-signer declined, so nothing was sent")
        case .timedOut?: return String(localized: "Your co-signer did not answer, so nothing was sent")
        case .notTheSigner?: return String(localized: "That wallet is not your co-signer, so nothing was sent")
        case .unavailable?, .malformedURI?, .gone?: return String(localized: "Could not reach your co-signer's wallet, so nothing was sent")
        default: return String(localized: "Not sent")
        }
    }

    /// `work` with the sheet it raises (`SignerAsk`): Cancel or pulling the
    /// sheet down cancels `work` and throws `CancellationError`; the sheet
    /// comes down however `work` ends.
    static func asking<T: Sendable>(signer: String?, title: String? = nil, reads: Bool = false,
                                    _ work: @escaping @Sendable (SignerAsk) async throws -> T) async throws -> T {
        let about = SignerAbout.now, keySigned = SignerAbout.keySigned
        let ask = await MainActor.run { SignerAsk(signer: signer, title: title, reads: reads, about: about, keySigned: keySigned) }
        // A connect answers the tap at once; its link follows.
        if reads { await ask.raise() }
        let task = Task { try await work(ask) }
        await MainActor.run {
            ask.stop = { task.cancel() }
            if ask.cancelled { task.cancel() }
        }
        defer { Task { @MainActor in ask.done() } }
        do {
            return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
        } catch {
            if await MainActor.run(body: { ask.cancelled }) { throw CancellationError() }
            throw error
        }
    }

    /// One scan for several networks: the wallet is paired on
    /// the first network's ask, for every network the batch names, and each
    /// later ask rides the same session; `finish` tears it down.
    actor Batch {
        let owner: String
        let chainIds: [Int]
        private var pairing: YourAccountSignerLink.Pairing?

        init(owner: String, chainIds: [Int]) {
            self.owner = owner
            self.chainIds = chainIds
        }

        nonisolated func coSigner(chainId: Int) -> YourAccountChain.CoSigner {
            YourAccountChain.CoSigner(owner: owner) { _, typedData in
                try await self.sign(typedData, chainId: chainId)
            }
        }

        /// One sheet for the pairing and the ask; Use another wallet
        /// lets the batch's pairing go and pairs again in it, so later
        /// networks ride the new one.
        private func sign(_ typedData: String, chainId: Int) async throws -> [UInt8] {
            let owner = self.owner, chainIds = self.chainIds
            let start = pairing?.chainIds.contains(chainId) == true ? pairing : nil
            // The pairing asked, as it stands when the ask ends: nil once Use
            // another wallet let it go and no other paired.
            let held = OSAllocatedUnfairLock(initialState: start)
            defer {
                let now = held.withLock { $0 }
                // A pairing for other networks, never touched, stays.
                if now != nil || start != nil { pairing = now }
            }
            return try await SignerRequestSheet.asking(signer: owner) { ask in
                await ask.offerSwitch()
                while true {
                    let current: YourAccountSignerLink.Pairing
                    if let p = held.withLock({ $0 }) {
                        current = p
                    } else {
                        current = try await YourAccountSignerLink.connect(signer: owner, chainIds: chainIds) { ask.pair($0, opening: owner) }
                        held.withLock { $0 = current }
                    }
                    do {
                        // Asked with the sheet up and its Cancel, as
                        // a kept session is: no second scan, a way out, shown
                        // once the request is out and its switch is heard.
                        return try await YourAccountSignerLink.request(current, typedData: typedData, chainId: chainId,
                                                                       resend: ask.resends, switching: ask.switches,
                                                                       sent: { ask.ask(kept: nil) })
                    } catch YourAccountSignerLink.Failure.switched {
                        YourAccountSignerLink.close(current)
                        held.withLock { $0 = nil }
                    }
                }
            }
        }

        func finish() {
            if let pairing { YourAccountSignerLink.close(pairing) }
            pairing = nil
        }
    }

    /// A wallet's addresses, read to follow them and nothing else: the
    /// session grants no methods and is closed before they are handed over.
    static func follow() async throws -> WalletConnectBridge.ConnectOutcome {
        try await asking(signer: nil, title: String(localized: "Connect a wallet"), reads: true) { ask in
            try await WalletConnectBridge.connect(open: { ask.pair($0); return true })
        }
    }

    /// A wallet chosen as the Signer: scanned once, its first
    /// address taken once it signs the proof, the session closed.
    static func choose(on chainIds: [Int], account: String) async throws -> String {
        try await asking(signer: nil) { ask in
            let pairing = try await YourAccountSignerLink.connect(signer: nil, chainIds: chainIds) { ask.pair($0) }
            defer { YourAccountSignerLink.close(pairing) }
            try await YourAccountSignerLink.prove(pairing, account: account)
            return pairing.signer
        }
    }

    /// A typed address proven before it is added: its wallet
    /// connects as that address and signs the proof.
    static func prove(signer: String, on chainIds: [Int], account: String) async throws {
        try await asking(signer: signer) { ask in
            let pairing = try await YourAccountSignerLink.connect(signer: signer, chainIds: chainIds) { ask.pair($0) }
            defer { YourAccountSignerLink.close(pairing) }
            try await YourAccountSignerLink.prove(pairing, account: account)
        }
    }

    /// The words for a proof that failed, or nil for any other failure.
    static func proofWords(_ error: Error) -> String? {
        switch error as? YourAccountSignerLink.Failure {
        case .notProven?: String(localized: "That wallet couldn't sign, so not added")
        case .notTheSigner?: String(localized: "That wallet connected as another address")
        case .refused?: String(localized: "Your wallet declined to sign, so nothing was added")
        default: nil
        }
    }

    /// The sheet over a pairing link, for the probes; the closure takes it down.
    @MainActor
    static func present(url: URL, signer: String?) -> @MainActor () -> Void {
        let ask = SignerAsk(signer: signer)
        ask.pair(url)
        return { ask.done() }
    }

    /// Show the sheet over whatever is on screen; the returned closure takes
    /// it down.
    @MainActor
    static func present(_ ask: SignerAsk) -> @MainActor () -> Void {
        let host = UIHostingController(rootView: SignerRequestSheet(ask: ask))
        host.view.backgroundColor = .systemBackground
        if let sheet = host.sheetPresentationController {
            sheet.detents = [.large()]
            sheet.prefersGrabberVisible = false
        }
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        top?.present(host, animated: true)
        return { [weak host] in host?.dismiss(animated: true) }
    }
}

/// What the Signer sheet shows while the Signer is asked, and the way out
/// of it: a pairing's link, or a kept session's wallet door.
/// Raised on the first of either; Cancel stops the ask through `stop`.
@MainActor @Observable
final class SignerAsk {
    /// Nil while one is being chosen: any wallet's first address.
    let signer: String?
    /// The sheet's title when the ask is not the Signer co-signing a send
    /// (an app's sign-in or send by the co-signer).
    let title: String?
    private(set) var link: URL?
    private(set) var door: URL?
    private(set) var kept = false
    /// The wallet asked, when it is one of `SignerSwitch.wallets`: by its
    /// session's own door, else the session naming the co-signer.
    private(set) var wallet: SignerSwitch.Wallet?
    /// A wallet picked before its link has come; it opens onto the link.
    @ObservationIgnored private var picked: SignerSwitch.Wallet?
    @ObservationIgnored private var switched = false
    private(set) var cancelled = false
    /// Ask again is offered once the wallet has had `askAgainAfter` to answer.
    private(set) var canAskAgain = false
    static let askAgainAfter: Duration = .seconds(10)
    /// Each Ask again, for the request waiting on the wallet.
    let resends = SignerSignal()
    /// Use another wallet, for the request waiting on the wallet.
    let switches = SignerSignal()
    /// Offered only where an ask listens for it (`offerSwitch`), never a row
    /// that does nothing.
    private(set) var canSwitch = false
    @ObservationIgnored private var offer: Task<Void, Never>?
    @ObservationIgnored var stop: @Sendable () -> Void = {}
    @ObservationIgnored private var close: (@MainActor () -> Void)?
    @ObservationIgnored private var closing = false

    /// Connecting to follow: an address is read and nothing is signed.
    let reads: Bool

    /// What is being signed, where the ask knows it.
    let about: SignerAbout?
    /// Your own key has signed it, so the sheet may say so.
    let keySigned: Bool

    init(signer: String?, title: String? = nil, reads: Bool = false, about: SignerAbout? = nil, keySigned: Bool = false) {
        self.about = about
        self.keySigned = keySigned
        self.signer = signer
        self.title = title
        self.reads = reads
    }

    /// The ask listens for Use another wallet.
    func offerSwitch() { canSwitch = true }

    /// Lets the wallet asked go and pairs another on the same ask:
    /// the sheet waits for the fresh link, then shows it.
    func useAnother() {
        guard !closing, canSwitch else { return }
        withAnimation(DS.Motion.standard) {
            kept = false
            door = nil
            wallet = nil
            canAskAgain = false
        }
        offer?.cancel()
        switched = true
        switches.fire()
    }

    /// A wallet opened onto the pairing's link from the sheet.
    func opened(_ w: SignerSwitch.Wallet) { wallet = w }

    /// A wallet's icon tapped before there is a link: the one asked is opened
    /// onto its request, asked again once it has had time to answer; another
    /// is asked instead, opened as soon as its link comes.
    func open(_ w: SignerSwitch.Wallet) {
        guard !closing else { return }
        if kept, w.name == wallet?.name {
            if canAskAgain { again() } else if let to = door ?? URL(string: "\(w.scheme)://") { UIApplication.shared.open(to) }
            return
        }
        guard !kept || canSwitch else { return }
        picked = w
        if kept { useAnother() }
    }

    func pair(_ url: URL) {
        link = url
        door = nil
        kept = false
        raise()
        if let picked, let link = SignerSwitch.link(picked, pairing: url) {
            wallet = picked
            UIApplication.shared.open(link)
        }
        picked = nil
    }

    /// A fresh pairing, the co-signer's own wallet opened onto it at once on
    /// the phone when it is known and on this phone. Not after another was
    /// chosen: that one was just let go.
    func pair(_ url: URL, opening signer: String) {
        pair(url)
        guard !switched, !closing, UIDevice.current.userInterfaceIdiom == .phone,
              let wallet = YourAccountSignerLink.walletHolding(signer),
              SignerRequestSheet.installedWallets().contains(where: { $0.name == wallet.name }),
              let link = SignerSwitch.link(wallet, pairing: url) else { return }
        self.wallet = wallet
        UIApplication.shared.open(link)
    }

    /// A Signer paired before: its request is already sent, so on the
    /// phone its wallet is opened onto it at once; the sheet's
    /// Open wallet stays for the way back, and a wallet on another device
    /// is approved there.
    func ask(kept door: URL?) {
        self.door = door
        wallet = door.flatMap { d in SignerSwitch.wallets.first { $0.scheme == d.scheme } }
            ?? wallet ?? (switched ? nil : signer.flatMap { YourAccountSignerLink.walletHolding($0) })
        link = nil
        kept = true
        raise()
        if let door, UIDevice.current.userInterfaceIdiom == .phone, !closing {
            UIApplication.shared.open(door)
        }
        offerAgain()
    }

    /// Ask the wallet the same question again and open it onto it.
    func again() {
        guard !closing else { return }
        resends.fire()
        if let door, UIDevice.current.userInterfaceIdiom == .phone { UIApplication.shared.open(door) }
        offerAgain()
    }

    private func offerAgain() {
        canAskAgain = false
        offer?.cancel()
        offer = Task { [weak self] in
            try? await Task.sleep(for: Self.askAgainAfter)
            guard !Task.isCancelled, let self, !self.closing else { return }
            withAnimation(DS.Motion.standard) { self.canAskAgain = true }
        }
    }

    func raise() {
        guard close == nil, !closing else { return }
        close = SignerRequestSheet.present(self)
    }

    /// Stops the ask and takes the sheet down at once, whatever the ask
    /// is waiting on.
    func cancel() {
        guard !cancelled, !closing else { return }
        cancelled = true
        stop()
        done()
    }

    /// Pulled down by hand is a Cancel; taken down by `done` is not.
    func dismissed() { if !closing { cancel() } }

    func done() {
        closing = true
        offer?.cancel()
        resends.finish()
        switches.finish()
        close?()
        close = nil
    }
}

extension YourAccountChain {
    /// The Signer an operation at both keys asks when its caller named none:
    /// the account's first Signer on `net`, through the Signer
    /// sheet. DEBUG's `-coSignWith` hands a throwaway's test key instead.
    static func defaultCoSigner(_ net: Network, _ account: String) async -> CoSigner? {
        #if DEBUG
        if let test = UserDefaults.standard.string(forKey: "coSignWith") { return ProbeCoSigner.make(test) }
        #endif
        guard let signer = try? await signers(net, account).first else { return nil }
        return SignerRequestSheet.coSigner(owner: signer, chainId: net.chainId)
    }
}
