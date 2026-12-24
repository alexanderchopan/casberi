import SwiftUI

/// **NODES, UNDER YOUR ACCOUNT (prd §1509 item 5, §1517, canvas figure 14).**
/// Each network takes an address or reads its public nodes (no switch since
/// §1833), and an address is checked against the network's chain id before
/// it is used; a paste checks itself. One sentence says what Tor no longer
/// covers.
@MainActor @Observable
final class OwnNodeModel {
    static let shared = OwnNodeModel()
    var settings = OwnNodeStore.settings
    /// What is typed per network, and what its check said.
    var typed: [Int: String] = [:]
    var verdicts: [Int: OwnNode.Verdict] = [:]
    var checking: Set<Int> = []

    private var demo: Bool { YourAccountDemo.isOn }

    func load() {
        if demo {
            settings = YourAccountDemo.ownNode
            verdicts = YourAccountDemo.ownNodeVerdicts
        } else {
            settings = OwnNodeStore.settings
        }
        for (id, address) in settings.nodes { typed[Int(id) ?? 0] = typed[Int(id) ?? 0] ?? address }
    }

    /// What the field types; a paste is checked at once (prd §1833).
    func type(_ text: String, key: Int, check: @escaping () async -> Void) {
        let old = typed[key] ?? ""
        typed[key] = text
        if OwnNode.isPaste(from: old, to: text) { Task { await check() } }
    }

    /// Check the typed address; kept only when it answers for this network.
    func check(_ net: YourAccountOp.Network) async {
        let text = typed[net.chainId] ?? ""
        guard !checking.contains(net.chainId) else { return }
        if demo {
            verdicts[net.chainId] = OwnNode.normalized(text) == nil ? .notAnAddress
                : .answers(chainId: net.chainId, block: 31_882_104)
            return
        }
        checking.insert(net.chainId)
        defer { checking.remove(net.chainId) }
        let (verdict, url) = await OwnNodeStore.check(text, chainId: net.chainId)
        verdicts[net.chainId] = verdict
        if case .answers = verdict, let url {
            settings.nodes[String(net.chainId)] = url
            OwnNodeStore.save(settings)
        }
        #if DEBUG
        NSLog("ownNode| %@ %@ → %@", net.name, url ?? text, OwnNode.words(verdict, network: net.name, expected: net.chainId).text)
        #endif
    }

    /// Back to the public nodes for this network.
    func useList(_ net: YourAccountOp.Network) { useList(key: net.chainId) }

    func useList(key: Int) {
        settings.nodes[String(key)] = nil
        typed[key] = nil
        verdicts[key] = nil
        if !demo { OwnNodeStore.save(settings) }
    }

    /// Your beacon node (`ChainVerify`): it must be Ethereum mainnet's and
    /// serve the light client's routes. Helios asks it from the next read.
    func checkBeacon() async {
        let key = ChainVerify.beaconKey
        let text = typed[key] ?? ""
        guard !checking.contains(key) else { return }
        if demo {
            verdicts[key] = OwnNode.normalized(text) == nil ? .notAnAddress : .answers(chainId: 1, block: 13_201_664)
            return
        }
        checking.insert(key)
        defer { checking.remove(key) }
        let (verdict, url) = await ChainVerifyStore.checkBeacon(text)
        verdicts[key] = verdict
        if case .answers = verdict, let url {
            settings.nodes[String(key)] = url
            OwnNodeStore.save(settings)
        }
    }

    /// Aztec's node (prd §1700f item 3): checked for Aztec mainnet first. The
    /// engine reads it from its next start.
    func checkAztec() async {
        let key = OwnNodeStore.aztecKey
        let text = typed[key] ?? ""
        guard !checking.contains(key) else { return }
        if demo {
            verdicts[key] = OwnNode.normalized(text) == nil ? .notAnAddress : .answers(chainId: key, block: 84_102)
            return
        }
        checking.insert(key)
        defer { checking.remove(key) }
        let (verdict, url) = await OwnNodeStore.checkAztec(text)
        verdicts[key] = verdict
        if case .answers = verdict, let url {
            settings.nodes[String(key)] = url
            OwnNodeStore.save(settings)
        }
    }
}

/// The page's head: the wallet's card, as every page opens (`DSOpening`),
/// saying how many networks read from your node.
///
/// **A HEAD CARD AGAIN (owner, 2026-12-24, the canvas "Aligning the pages off
/// Home": "Build them"; amends prd §1969 item 8).** The box that ruling
/// dropped was a fixed height, mostly black; this one hugs its words.
struct OwnNodeFigure: View {
    let model = OwnNodeModel.shared

    var body: some View {
        let n = model.settings.networks
        DSOpening {
            DSTypedHead(caption: WalletSection.nodes.label, figure: "\(n)",
                        line: n == 1 ? String(localized: "network reads from your node")
                                     : String(localized: "networks read from your node"))
        }
        .task { model.load() }
    }
}

/// A row per network, inside the page's one bubble: its mark, its name, the
/// node it reads from and what the check said. A row opens in place, as a
/// group does on Home, onto the address, Check and Use public nodes.
struct OwnNodeRows: View {
    @Bindable var model = OwnNodeModel.shared
    /// The networks opened by hand; one that is being typed or checked, or
    /// whose address failed, stands open by itself.
    @State private var opened: Set<Int> = []

    var body: some View {
        ForEach(YourAccountOp.networks) { net in
            network(net)
        }
        // Chain verification (`ChainVerify`): Ethereum's reads are
        // checked against the beacon chain, from yours or a public one.
        if ChainVerifyStore.available {
            block(name: ChainVerify.beaconTitle, key: ChainVerify.beaconKey, prompt: ChainVerify.beaconPrompt,
                  words: ChainVerify.beaconWords,
                  check: { await model.checkBeacon() }, useList: { model.useList(key: ChainVerify.beaconKey) })
        }
        // Your Aztec account reads Aztec (prd §1700f item 3).
        if AztecAccountStore.shared.isShown {
            block(name: String(localized: "Aztec"), key: OwnNodeStore.aztecKey,
                  check: { await model.checkAztec() }, useList: { model.useList(key: OwnNodeStore.aztecKey) })
        }
    }

    private func network(_ net: YourAccountOp.Network) -> some View {
        block(name: net.name, key: net.chainId, check: { await model.check(net) }, useList: { model.useList(net) })
    }

    /// Ethereum's line: its last read checked against the beacon chain, or
    /// why not.
    @ViewBuilder private func verification(_ key: Int) -> some View {
        if key == ChainVerify.chainId, ChainVerifyStore.available,
           let said = ChainVerify.words(ChainVerifyModel.shared.state) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: said.label).dsText(.label15).foregroundStyle(DS.textSecondary)
                Spacer(minLength: DS.Space.s2)
                Text(verbatim: said.text).dsText(.label15).foregroundStyle(said.ok ? DS.confirmInk : DS.attentionInk)
                    .multilineTextAlignment(.trailing)
            }
        }
    }

    /// Each network's bundled mark, by the name its row says.
    private static let marks = ["Ethereum": "brand-eth", "Base": "brand-l2b-base",
                                "Robinhood": "brand-l2b-robinhood", "Aztec": "brand-aztec"]

    /// Where a network reads from, for its row's second line: your node's
    /// host, else the public nodes.
    private func reads(_ key: Int) -> String {
        guard let saved = model.settings.nodes[String(key)] else { return String(localized: "Public nodes") }
        return URL(string: saved)?.host ?? saved
    }

    /// One network: its row, and under it, opened, the address and its acts.
    @ViewBuilder private func block(name: String, key: Int, prompt: String = OwnNode.fieldPrompt,
                                    words: ((OwnNode.Verdict) -> (text: String, ok: Bool))? = nil,
                                    check: @escaping () async -> Void,
                                    useList: @escaping () -> Void) -> some View {
        let said = model.verdicts[key].map { words?($0) ?? OwnNode.words($0, network: name, expected: key) }
        let saved = model.settings.nodes[String(key)] != nil
        let typing = !(model.typed[key] ?? "").isEmpty && !saved
        let open = opened.contains(key) || typing || model.checking.contains(key) || said?.ok == false
        Button {
            DSHaptic.selection()
            withAnimation(DS.Motion.standard) {
                if opened.contains(key) { opened.remove(key) } else { opened.insert(key) }
            }
        } label: {
            DSFeedRow(name: name, line: Text(verbatim: reads(key))) {
                // The network's own mark, as Home's places wear; the beacon
                // chain is Ethereum's.
                DSPlaceMark(mark: Self.marks[name] ?? "brand-eth")
            } trailing: {
                if model.checking.contains(key) {
                    DSSpinner()
                } else if let said {
                    Text(verbatim: said.ok ? said.text : String(localized: "Not used")).dsText(.label15)
                        .foregroundStyle(said.ok ? DS.confirmInk : DS.destructiveInk)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityHint(open ? Text("Closes its address") : Text("Opens its address"))
        .walletListRow()
        if open {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                TextField(prompt,
                          text: Binding(get: { model.typed[key] ?? "" }, set: { model.type($0, key: key, check: check) }))
                    .dsText(.mono20)
                    .foregroundStyle(DS.textPrimary)
                    .tint(DS.pickInk)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit { Task { await check() } }
                    .frame(minHeight: 44)
                if let said, !said.ok, !model.checking.contains(key) {
                    Text(verbatim: said.text).dsText(.label15).foregroundStyle(DS.destructiveInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                verification(key)
                if !(model.typed[key] ?? "").isEmpty || saved {
                    HStack(spacing: DS.Space.s6) {
                        Button { Task { await check() } } label: {
                            Text("Check").dsText(.body20).foregroundStyle(DS.pickInk).frame(minHeight: 44)
                        }
                        .buttonStyle(RowPress())
                        Button { useList() } label: {
                            Text(OwnNode.usePublic).dsText(.body20).foregroundStyle(DS.textSecondary).frame(minHeight: 44)
                        }
                        .buttonStyle(RowPress())
                    }
                }
            }
            .padding(.leading, DS.Mark.row + DS.Space.s3)
            .padding(.bottom, DS.Space.s2)
            .walletListRow()
        }
    }
}
