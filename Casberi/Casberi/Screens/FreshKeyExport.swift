import SwiftUI
import UIKit
import LocalAuthentication
import P256K

/// **MONEY AT A FRESH ADDRESS CAN BE EXPORTED (improve spec 2026-12-10
/// item 16).** A fresh receive address (`FreshAddress`) that money reached
/// and that has not moved it on (too little for gas, a failed move, a dollar
/// waiting for gas) held money only Casberi could move. Export keys lists
/// each one under Public, as it lists the Safe, and its line opens a page
/// that shows the address's key behind Face ID, blurred until held.
///
/// The key is derived on the tap (`FreshSigner.key`), never in a body, and
/// lives only while the page is up.
enum FreshExport {
    /// The addresses that may still hold money: arrived and not deposited.
    /// A `.waiting` address holds nothing; a `.moved` one put it in the pool.
    /// An address of the device-only root (`root == nil`) is Sepolia's and
    /// derives from no root in iCloud Keychain, so it is left out.
    static func funded(_ entries: [FreshAddress.Entry]) -> [FreshAddress.Entry] {
        entries.filter { entry in
            guard entry.root != nil else { return false }
            switch entry.state {
            case .waiting, .moved: return false
            case .moving, .tooLittle, .failed, .needsGas, .sent: return true
            }
        }
    }

    /// The network's name for a line.
    static func networkName(_ chainId: Int) -> String {
        switch chainId {
        case 1: "Ethereum"
        case 8453: "Base"
        case 42161: "Arbitrum"
        case 10: "Optimism"
        case 11_155_111: "Sepolia"
        default: String(localized: "Chain \(chainId)")
        }
    }

    /// Face ID (the passcode only with no biometrics), then the key. Nil when refused or not
    /// derivable.
    @MainActor
    static func reveal(_ entry: FreshAddress.Entry) async -> YourAccountExport.Key? {
        guard let root = entry.root else { return nil }
        let reason = String(localized: "Show the key of a receive address")
        guard await OwnerCheck.ask(reason: reason),
              let key = try? FreshSigner.key(entry.index, root: root) else { return nil }
        let hex = key.dataRepresentation.map { String(format: "%02x", $0) }.joined()
        guard hex.count == 64 else { return nil }
        return YourAccountExport.Key(address: entry.address, hex: hex)
    }

    /// Raised over whatever is on screen, as `MoveExportKey` is.
    @MainActor
    static func present(_ entry: FreshAddress.Entry, key: YourAccountExport.Key) {
        let host = UIHostingController(rootView: FreshKeyPage(entry: entry, key: key))
        host.view.backgroundColor = UIColor(DS.surfaceSheet)
        if let sheet = host.sheetPresentationController {
            sheet.detents = [.large()]
            sheet.prefersGrabberVisible = false
        }
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        top?.present(host, animated: true)
    }
}

/// One fresh address's key: the address, the key blurred until held, Copy.
struct FreshKeyPage: View {
    let entry: FreshAddress.Entry
    let key: YourAccountExport.Key
    @State private var revealed = false
    @State private var copied = false

    var body: some View { secretBody.modifier(ShowsSecret()) }

    @ViewBuilder private var secretBody: some View {
        DSTray(title: String(localized: "Private key"), height: 560, detents: [.large]) {
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                Text(verbatim: "\(FreshExport.networkName(entry.network)) · \(AddressTail.short(entry.address))")
                    .dsText(.subhead15).foregroundStyle(DS.textSecondary)
                well
                Button {
                    DSPasteboard.copySensitive(key.hex)
                    withAnimation(DS.Motion.standard) { copied = true }
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1.2))
                        withAnimation(DS.Motion.standard) { copied = false }
                    }
                } label: {
                    VStack(spacing: DS.Space.s1) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                            .dsGlyph(.title).foregroundStyle(DS.pickInk)
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 36, height: 36)
                        Text(verbatim: copied ? String(localized: "Copied") : String(localized: "Copy"))
                            .dsText(.subhead15).foregroundStyle(DS.textPrimary)
                    }
                    .frame(minWidth: 64, minHeight: DS.Hit.min)
                }
                .buttonStyle(PressSpring())
                DSFootnote("Import it into any wallet as a private key; the money at this address is there.")
            }
        }
        .background(DS.surfaceSheet.ignoresSafeArea())
    }

    /// Blurred until held: the key is on screen only while a finger is.
    private var well: some View {
        ZStack {
            Text(verbatim: key.grouped)
                .dsText(.mono20)
                .foregroundStyle(DS.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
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
        .accessibilityLabel(Text("Your private key, hidden"))
        .accessibilityAction(named: Text("Show")) { withAnimation(DS.Motion.standard) { revealed.toggle() } }
    }
}
