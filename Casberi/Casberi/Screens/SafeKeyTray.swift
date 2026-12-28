import SwiftUI
import SwiftData

/// **A KEY HAS ITS OWN PAGE.** The Safe page lists this phone's
/// two keys as lines; a line opens this tray, which holds what stood on the
/// page in three small paragraphs and a red row: the address and Copy, what
/// it signs for, how to add it to a Safe, and Delete.
///
/// The second key is the **Secure Enclave key**, Apple's own name for where
/// it lives. It was "the vault-chip key", a word only Casberi used (user:
/// "what is a 'vault chip key'").
struct SafeKeyTray: View {
    enum Key: String {
        case signer = "key.signer"
        case enclave = "key.enclave"

        var title: String {
            self == .signer ? String(localized: "Signing key") : String(localized: "Secure Enclave key")
        }
    }

    let key: Key
    /// Nil while the Secure Enclave key's signer address is being read.
    let address: String?
    /// Re-enrolling Face ID erased it.
    let erased: Bool
    /// What it signs for; nil until the read answers.
    let standing: SafeSigner.StandingReport?
    /// The page owns the stores, so it does the deleting and the making.
    let onDelete: () -> Void
    let onRemake: () -> Void

    @Environment(ShellChrome.self) private var chrome
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var confirmDelete = false

    /// Never true from a read that failed: offering "set up a Safe" to
    /// somebody who already has three would deploy one they did not need.
    private var needsASafe: Bool {
        guard key == .signer, let report = standing else { return false }
        return report.reachable && report.safes.isEmpty
    }

    /// As tall as its words: the Secure Enclave key says one thing and offers
    /// two, and 520 left half the sheet empty over Delete. The signing key
    /// also lists the Safes it signs for.
    private var height: CGFloat {
        guard key == .enclave else { return 520 }
        return erased ? 220 : 340
    }

    var body: some View {
        DSTray(title: key.title, height: height, detents: [.height(height), .large]) {
            VStack(alignment: .leading, spacing: 0) {
                if erased {
                    DSProse.text("Re-enrolling Face ID erased this key. Have an owner swap it out.")
                        .dsText(.body20).foregroundStyle(DS.destructiveInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, DS.Space.s2)
                    AccountLine(label: key.title, end: .acts(String(localized: "Make a new key"))) {
                        onRemake()
                        dismiss()
                    }
                } else {
                    lines
                    Text(key == .enclave ? how + " " + cost : how)
                        .dsText(.body20).foregroundStyle(DS.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, DS.Space.s4)
                    if needsASafe, let url = URL(string: "https://app.safe.global/new-safe/create") {
                        AccountLine(label: String(localized: "Set up a Safe"), end: .leaves) { openURL(url) }
                    }
                    if key == .signer {
                        DSFootnote(prose: cost)
                            .padding(.top, DS.Space.s3)
                    }
                    Spacer(minLength: DS.Space.s4)
                    AccountLine(label: key == .signer
                                    ? String(localized: "Delete this phone's key")
                                    : String(localized: "Delete the Secure Enclave key"),
                                labelInk: DS.destructiveInk) { confirmDelete = true }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        // The one delete in this app whose undo is somebody ELSE's on-chain
        // transaction, so the confirm says so.
        .confirmationDialog(key == .signer ? Text("Delete this phone's signing key?")
                                           : Text("Delete the Secure Enclave key?"),
                            isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete the key", role: .destructive) {
                onDelete()
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if key == .signer {
                Text("There is no copy and no recovery phrase — this key exists only here. Have another owner swap this address out of the Safe first, or the Safe is one signature short. No undo.")
            } else {
                Text("This key lives only on this phone. Swap it out of the Safe first, or the Safe is one short. No undo.")
            }
        }
    }

    @ViewBuilder private var lines: some View {
        if let address {
            AccountLine(label: String(localized: "Address"), value: AddressTail.short(address),
                        end: .acts(String(localized: "Copy"))) {
                DSPasteboard.copy(address)
                chrome.flash(String(localized: "Address copied"))
            } trailing: {
                WalletFace(address: address, size: DS.Face.row, circular: true)
            }
        } else {
            AccountLine(label: String(localized: "Address"),
                        value: String(localized: "reading its signer address…"))
        }
        if let report = standing, report.reachable {
            // An N-of-N Safe cannot be repaired after an owner is lost, so
            // this is said about the Safe the person has, louder than the rest.
            ForEach(report.needingASpareOwner, id: \.safeAddress) { safe in
                SafeSpareOwnerLine(address: safe.safeAddress, owners: safe.ownerCount)
            }
            if report.needingASpareOwner.isEmpty, !report.safes.isEmpty {
                AccountLine(label: report.safes.count == 1
                                ? String(localized: "Signing for one Safe")
                                : String(localized: "Signing for \(report.safes.count) Safes"),
                            labelInk: DS.textSecondary)
            }
        }
    }

    /// How it gets into a Safe.
    private var how: String {
        if key == .enclave { return String(localized: "From your other wallet, add this phone as owner.") }
        return needsASafe
            ? String(localized: "Make a Safe with your other wallet, then add this address.")
            : String(localized: "Add this address as owner and set threshold 2.")
    }

    /// What having it costs. That a Secure Enclave key can't leave the phone
    /// is its name's to say, and Delete's.
    private var cost: String {
        key == .signer
            ? String(localized: "No recovery phrase. Add a third owner.")
            : String(localized: "That wallet deploys its signer once.")
    }
}

/// A Safe that needs every owner cannot be repaired after one is lost, so
/// the Safe page and the key's tray say it in the same words.
struct SafeSpareOwnerLine: View {
    let address: String
    let owners: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
            Image(systemName: "exclamationmark.triangle.fill").dsGlyph(.body)
                .foregroundStyle(DS.destructive)
            DSProse.text("\(AddressTail.short(address)) needs all \(owners) owners. Add one more as a spare.")
                .dsText(.body20).foregroundStyle(DS.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: AccountLines.pitch)
    }
}
