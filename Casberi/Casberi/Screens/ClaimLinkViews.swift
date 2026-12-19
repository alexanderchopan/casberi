import SwiftUI

/// **THE LINK, TO GIVE (docs/specs/claim-links-spec.md).** Copy, Share and
/// Print, never the link printed on the screen: whoever holds it can claim
/// the money, so it leaves the phone only where you send it. Print is a card
/// with its QR, on paper only (`ClaimLinkPrint`).
struct ClaimLinkGive: View {
    let url: String
    /// What it holds ("25 USDC"), for the printed card.
    let figure: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DSCopyRow(value: url, label: "Copy link")
            ShareLink(item: url) {
                DSDoorRowLabel(icon: "square.and.arrow.up", title: Text("Share link"))
            }
            .buttonStyle(RowPress())
            DSDoorRow(icon: "printer", title: Text("Print")) { ClaimLinkPrint.print(url: url, figure: figure) }
            DSFootnote("Anyone with this link can claim it. Send it only to the person it's for.")
        }
    }
}

/// **ONE LINK, WHAT BECAME OF IT (docs/specs/claim-links-spec.md).** Behind
/// its row in Holdings › Private: where it waits, since when, and the two
/// things to do with it: give it again, or take it back.
struct ClaimLinkSheet: View {
    let link: ClaimLink.Link

    @Environment(\.dismiss) private var dismiss
    @State private var confirming = false
    @State private var taking = false
    @State private var failed: String?

    private var live: ClaimLink.Link { ClaimLinks.shared.links.first { $0.id == link.id } ?? link }

    static func figure(_ link: ClaimLink.Link) -> String {
        PrivateMoney.figure(link.held ?? "0", decimals: link.decimals, symbol: link.symbol)
    }

    var body: some View {
        let l = live
        DSTray(title: String(localized: "Link · \(Self.figure(l))"), height: 360) {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                Text(verbatim: stateWords(l))
                    .dsText(.body20)
                    .foregroundStyle(ClaimLink.nudges(l, now: .now) || failed != nil ? DS.attentionInk : DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if l.state == .waiting {
                    if let url = ClaimLinks.shared.url(l) { ClaimLinkGive(url: url, figure: Self.figure(l)) }
                    DSDoorRow(icon: "arrow.uturn.backward", title: Text(taking ? "Taking it back…" : "Take it back")) {
                        guard !taking else { return }
                        confirming = true
                    }
                    .confirmationDialog(String(localized: "Take back \(Self.figure(l))?"), isPresented: $confirming, titleVisibility: .visible) {
                        Button(String(localized: "Take it back")) { take(l) }
                    } message: {
                        Text("It goes to your public account on \(ClaimLink.name(l.chainId) ?? ""), less its gas, and the link stops working.")
                    }
                }
            }
        }
    }

    private func stateWords(_ l: ClaimLink.Link) -> String {
        if let failed { return failed }
        let network = ClaimLink.name(l.chainId) ?? ""
        let since = (l.sent ?? l.made).formatted(.relative(presentation: .named))
        switch l.state {
        case .made: return String(localized: "On its way to the link on \(network)")
        case .waiting:
            return ClaimLink.nudges(l, now: .now)
                ? String(localized: "Not claimed for a week, on \(network)")
                : String(localized: "Waiting to be claimed on \(network), sent \(since)")
        case .claimed: return String(localized: "Claimed on \(network)")
        case .back: return String(localized: "Taken back to your public account on \(network)")
        }
    }

    private func take(_ l: ClaimLink.Link) {
        taking = true
        failed = nil
        Task {
            do {
                _ = try await ClaimLinks.shared.takeBack(l)
                DSHaptic.success()
            } catch {
                failed = ClaimLinks.words(error)
            }
            taking = false
        }
    }
}
