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
/// connection down ends it too. A Signer already paired is asked again with
/// no code: the sheet says to approve in its wallet and opens it.
struct SignerRequestSheet: View {
    let ask: SignerAsk
    private var signer: String? { ask.signer }
    @State private var copiedInstead = false
    /// A wallet was opened from here, so an answer is on its way.
    @State private var opened = false
    /// The wallets on this phone with their own link, asked once.
    @State private var installed: [SignerSwitch.Wallet] = []
    /// A phone cannot scan its own screen (user: "it's only relevant if you
    /// had another phone"): there the wallet on this phone leads and the code
    /// is small, for a second device; an iPad or a Mac leads with the code.
    private let onPhone = UIDevice.current.userInterfaceIdiom == .phone

    var body: some View {
        DSTray(title: ask.title ?? (signer == nil ? String(localized: "Your co-signer") : String(localized: "Your co-signer signs too")),
               height: onPhone ? 420 : 600, detents: [.large]) {
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                if ask.kept {
                    kept
                } else if let url = ask.link {
                    pairing(url)
                }
                // Connecting only reads, so nothing is being waited on until
                // a wallet has been opened.
                if !ask.reads || ask.link == nil || opened { waiting }
                // What Use another wallet asks of the other wallet.
                if ask.kept, ask.canSwitch, let signer {
                    DSFootnote("It must hold \(AddressTail.short(signer, wholeUpTo: 4))'s key.")
                }
                let acts = replies
                if !acts.isEmpty { DSReplyActs(acts: acts, largest: 1) }
            }
        }
        .onAppear { installed = Self.installedWallets() }
        .onDisappear { ask.dismissed() }
    }

    /// The sheet's verbs answer on your side, as a transaction's do: Cancel
    /// the quiet one, the wallet's door last.
    private var replies: [DSReplyActs.Act] {
        var out: [DSReplyActs.Act] = []
        if !ask.reads {
            out.append(.init(String(localized: "Cancel"), id: "cancel", quiet: true) { ask.cancel() })
        }
        // Out of a wallet that will not answer, the ask kept: the same
        // signature over a fresh pairing.
        if ask.kept, ask.canSwitch, signer != nil {
            out.append(.init(String(localized: "Use another wallet"), id: "another", quiet: true) { ask.useAnother() })
        }
        // No answer yet: the same question again, and the wallet reopened
        // onto it.
        if ask.canAskAgain {
            out.append(.init(String(localized: "Ask again"), id: "again") { ask.again() })
        }
        // Opened, never asked `canOpenURL` first: a wallet's own scheme is
        // not one this app declares, so the answer would always be no.
        if ask.kept, let door = ask.door {
            out.append(.init(String(localized: "Open wallet"), id: "open") { UIApplication.shared.open(door) })
        }
        return out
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

    /// A Signer paired before: no code, its wallet asked again.
    private var kept: some View {
        Text(signer.map { String(localized: "Approve in the wallet holding \(AddressTail.short($0, wholeUpTo: 4)).") }
             ?? String(localized: "Approve in your wallet."))
            .dsText(.body20)
            .foregroundStyle(DS.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func pairing(_ url: URL) -> some View {
                Text(ask.reads ? String(localized: "Casberi sees the address and can't move anything.") : onPhone
                     ? (signer.map { String(localized: "Approve in the wallet holding \(AddressTail.short($0, wholeUpTo: 4)).") }
                        ?? String(localized: "Approve twice in the wallet you want: connect, then sign."))
                     : (signer.map { String(localized: "Scan with \(AddressTail.short($0, wholeUpTo: 4)) in its wallet, then approve.") }
                        ?? String(localized: "Scan, then approve twice: connect, then sign.")))
                    .dsText(.body20)
                    .foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if !onPhone, let code = Self.code(url.absoluteString) {
                    codeImage(code, side: 260)
                        .frame(maxWidth: .infinity)
                }
                doors(url)
                if onPhone, let code = Self.code(url.absoluteString) {
                    // The second device's door, last and small: a code, and
                    // the one line saying who it is for.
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
                    .padding(.top, DS.Space.s3)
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
            .background(Color.white, in: RoundedRectangle(cornerRadius: DS.Radius.widget))
            .accessibilityLabel(Text("WalletConnect code"))
    }

    private var waiting: some View {
        HStack(spacing: DS.Space.s2) {
            DSSpinner()
            Text(ask.reads && ask.link == nil ? String(localized: "Getting a link")
                 : signer == nil ? String(localized: "Waiting for your wallet") : String(localized: "Waiting for your co-signer"))
                .dsText(.body20)
                .foregroundStyle(DS.textSecondary)
        }
    }

    /// One door per wallet on this phone, onto its own link (the
    /// bare `wc:` link went to whichever app claims it, Rainbow on the
    /// user's phone, and no other could be picked); none, the `wc:` door.
    @ViewBuilder private func doors(_ url: URL) -> some View {
        ForEach(SignerSwitch.doors(pairing: url, installed: { installed.contains($0) }), id: \.url) { door in
            if let wallet = door.wallet {
                walletRow(wallet) {
                    UIApplication.shared.open(door.url)
                    withAnimation(DS.Motion.standard) { opened = true }
                }
            } else {
                DSReplyActs(acts: [.init(String(localized: "Open wallet"), id: "open") {
                    // The wallet that claims WalletConnect's own link (Rainbow,
                    // Trust, Zerion…); none here, the link is copied instead.
                    if UIApplication.shared.canOpenURL(door.url) {
                        UIApplication.shared.open(door.url)
                        withAnimation(DS.Motion.standard) { opened = true }
                    } else {
                        DSPasteboard.copySensitive(door.url.absoluteString)
                        withAnimation(DS.Motion.standard) { copiedInstead = true }
                    }
                }], largest: 1)
            }
        }
        if copiedInstead {
            Text("No wallet opens it. Link copied: paste it in yours.")
                .dsText(.body20).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        DSCopyRow(value: url.absoluteString, label: "Copy link", sensitive: true)
    }

    /// A wallet on this phone by its own icon and name, as every app is drawn.
    private func walletRow(_ wallet: SignerSwitch.Wallet, _ act: @escaping () -> Void) -> some View {
        Button {
            DSHaptic.tap()
            act()
        } label: {
            HStack(spacing: DS.Space.s3) {
                Image(wallet.mark).resizable().scaledToFill()
                    .frame(width: DS.Mark.row, height: DS.Mark.row)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.appIcon(DS.Mark.row), style: .continuous))
                    .accessibilityHidden(true)
                Text(verbatim: wallet.name).dsText(.heading20).foregroundStyle(DS.textPrimary)
                Spacer(minLength: 0)
            }
            .frame(minHeight: DSFeed.headHeight)
            .padding(.vertical, DS.Space.s2)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityLabel(Text("Open \(wallet.name)"))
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
                                                                switching: ask.switches, show: { ask.pair($0) })
                }
            } catch {
                throw YourAccountChain.Failure(message: words(error))
            }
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
        let ask = await MainActor.run { SignerAsk(signer: signer, title: title, reads: reads) }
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
                        current = try await YourAccountSignerLink.connect(signer: owner, chainIds: chainIds) { ask.pair($0) }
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

    init(signer: String?, title: String? = nil, reads: Bool = false) {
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
            canAskAgain = false
        }
        offer?.cancel()
        switches.fire()
    }

    func pair(_ url: URL) {
        link = url
        door = nil
        kept = false
        raise()
    }

    /// A Signer paired before: its request is already sent, so on the
    /// phone its wallet is opened onto it at once; the sheet's
    /// Open wallet stays for the way back, and a wallet on another device
    /// is approved there.
    func ask(kept door: URL?) {
        self.door = door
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
