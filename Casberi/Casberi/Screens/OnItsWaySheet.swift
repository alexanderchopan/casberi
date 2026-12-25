import SwiftUI

/// **ONE THING ON ITS WAY, ITS STEPS.** The page behind a row of
/// the Wallet's On its way: what is travelling, then every step of its trip
/// in order. A step that is done wears the confirm check, the one under way
/// a clock, the ones ahead an empty circle. A trip that waits on you says
/// what it needs on its step, in amber, and the one row under the list is
/// the way on: the address it is waiting at, where the move is made. A
/// deposit Privacy Pools is checking offers Take it back there instead
/// (moved here from Needs you).
struct OnItsWaySheet: View {
    let item: OnItsWay.Item
    /// Opens Receive on the private address. Called once the sheet has gone
    /// (a sheet that raises Move while it closes is re-rendered without the
    /// shell's environment).
    var openAddress: () -> Void = {}
    /// Takes back the notes named, once the sheet has gone (as above).
    var takeBack: ([String]) -> Void = { _ in }
    /// Takes back the Railgun shields named, once the sheet has gone.
    var takeBackRailgun: ([String]) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @State private var opens = false
    @State private var confirming = false
    @State private var takes = false

    /// The notes Take it back would return, still kept and still checked.
    private var takeable: [PrivateMoney.Note] {
        let wanted = Set(item.commitments.map { $0.lowercased() })
        return PrivateMoneyStore.shared.notes.filter { wanted.contains($0.commitment.lowercased()) && $0.status == .waiting }
    }

    var body: some View {
        let notes = item.trip == .approval ? takeable : []
        let shields = item.trip == .railgun ? item.shields : []
        DSTray(title: item.title, height: CGFloat(200 + item.steps.count * 44
                                                  + (item.trip == .address || !notes.isEmpty || !shields.isEmpty ? 56 : 0))) {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                ForEach(item.steps.indices, id: \.self) { n in
                    row(n)
                }
                // The way on is a verb, so it answers on your side.
                let acts = replies(takes: !notes.isEmpty || !shields.isEmpty)
                if !acts.isEmpty {
                    DSReplyActs(acts: acts, largest: 1)
                        .padding(.top, DS.Space.s2)
                }
            }
        }
        .confirmationDialog(Text("Take back \(item.title)?"), isPresented: $confirming, titleVisibility: .visible) {
            Button(String(localized: "Take it back")) {
                takes = true
                dismiss()
            }
            Button(String(localized: "Cancel"), role: .cancel) {}
        } message: {
            // Where it goes, on the network it is on, and what it gives up.
            Text(!shields.isEmpty || notes.first?.chainId == PrivacyNetwork.ethereum.chainId
                 ? String(localized: "It goes back to your public account on Ethereum. This deposit won't be private.")
                 : String(localized: "It goes back to \(WalletPrivateAsks.owner) on Sepolia, in public."))
        }
        .onDisappear {
            if opens { openAddress() }
            if takes {
                if shields.isEmpty { takeBack(notes.map(\.commitment)) } else { takeBackRailgun(shields) }
            }
        }
    }

    /// Take it back gives the privacy up, so it is the quiet one.
    private func replies(takes: Bool) -> [DSReplyActs.Act] {
        var out: [DSReplyActs.Act] = []
        if takes {
            out.append(.init(String(localized: "Take it back"), id: "takeBack", quiet: true) { confirming = true })
        }
        if item.trip == .address {
            out.append(.init(String(localized: "Open the address"), id: "open") {
                opens = true
                dismiss()
            })
        }
        return out
    }

    private enum Phase { case done, now, ahead }

    private func phase(_ n: Int) -> Phase { n < item.current ? .done : n == item.current ? .now : .ahead }

    @ViewBuilder private func row(_ n: Int) -> some View {
        let phase = phase(n)
        let waits = phase == .now && item.needs != nil
        HStack(spacing: DS.Space.s3) {
            Group {
                switch phase {
                case .done:
                    Image(systemName: "checkmark.circle.fill").dsGlyph(.body).foregroundStyle(DS.confirm)
                case .now:
                    Image(systemName: "clock").dsGlyph(.body, weight: .regular)
                        .foregroundStyle(waits ? DS.attention : DS.textSecondary)
                case .ahead:
                    Image(systemName: "circle").dsGlyph(.body, weight: .regular).foregroundStyle(DS.textTertiary)
                }
            }
            .frame(width: 24)
            .accessibilityHidden(true)
            Text(verbatim: waits ? (item.needs ?? item.steps[n]) : item.steps[n])
                .dsText(phase == .now ? .heading20 : .body20)
                .foregroundStyle(waits ? DS.attentionInk : phase == .now ? DS.textPrimary : phase == .done ? DS.textSecondary : DS.textTertiary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(minHeight: DSFeed.headHeight)
        .accessibilityElement(children: .combine)
    }
}
