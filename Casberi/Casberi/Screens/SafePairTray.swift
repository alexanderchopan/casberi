import SwiftUI
import SwiftData

/// **PAIR AN APP, ON ITS OWN PAGE (prd §2052).** The `wc:` field stood on
/// the Safe page beside the typed-data field, two unnamed wells; each is a
/// line there now and its field is here.
struct SafePairTray: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.dismiss) private var dismiss
    @State private var link = ""

    var body: some View {
        DSTray(title: String(localized: "Pair an app"), height: 400) {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                SafePasteField(prompt: String(localized: "Paste a wc: pairing link"), text: $link, lines: 3)
                DSSlabDoor(title: SafePeer.state.pairing ? String(localized: "Pairing…") : String(localized: "Pair a Safe app"),
                           systemImage: "link", opens: false) {
                    let uri = link
                    link = ""
                    Task {
                        switch await SafePeer.pair(uri: uri, context: { modelContext }) {
                        case .success:
                            chrome.flash(String(localized: "Paired"), detail: String(localized: "The app can ask this phone to sign"), tone: .success)
                            dismiss()
                        case .failure(let error):
                            chrome.flash(SafeScreen.pairSentence(error), tone: .failure)
                        }
                    }
                }
                DSFootnote("In the Safe app, connect by WalletConnect and paste the link here. It can ask for Safe transactions, statements and recoveries only.")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

/// **READ A PASTED REQUEST, ON ITS OWN PAGE (prd §2052, §913 tier 0).** The
/// typed data of a Safe transaction, a Safe message or a recovery; what it
/// reads is handed back to the page, which raises the ask once this tray
/// has gone (one screen, one sheet).
struct SafeRequestTray: View {
    /// This phone's signing address, for the ask.
    let address: String
    let onRead: (SafePeer.PendingAsk) -> Void

    @Environment(ShellChrome.self) private var chrome
    @Environment(\.dismiss) private var dismiss
    @State private var request = ""

    var body: some View {
        DSTray(title: String(localized: "Read a pasted request"), height: 400) {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                SafePasteField(prompt: String(localized: "Paste a signing request (typed data)"), text: $request, lines: 4)
                DSSlabDoor(title: String(localized: "Read the request"), systemImage: "text.magnifyingglass", opens: false) {
                    read()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func read() {
        let text = request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        guard let typed = EIP712.parse(text) else {
            chrome.flash(String(localized: "Can't read that"), detail: String(localized: "It isn't typed data"), tone: .failure)
            return
        }
        switch SafePeerRequest.ask(from: typed, chainId: nil) {
        case .success(let ask):
            onRead(SafePeer.PendingAsk(topic: "pasted", requestId: .left(UUID().uuidString),
                                       app: String(localized: "A pasted request"),
                                       address: address, ask: ask))
            dismiss()
        case .failure(let refusal):
            chrome.flash(SafePeer.sentence(for: refusal, method: "paste"), tone: .failure)
        }
    }
}

/// The well both trays paste into.
private struct SafePasteField: View {
    let prompt: String
    @Binding var text: String
    let lines: Int

    var body: some View {
        TextField(prompt, text: $text, axis: .vertical)
            .dsText(.body20)
            .foregroundStyle(DS.textPrimary)
            .tint(DS.pickInk)
            .keyboardType(.asciiCapable)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .lineLimit(1...lines)
            .padding(.horizontal, DS.Space.s3)
            .frame(minHeight: DSActRow.wellHeight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .dsWell(cornerRadius: DS.Radius.control, recessed: true)
    }
}
