import SwiftUI

/// **NODES, UNDER YOUR ACCOUNT (canvas figure 14).**
/// Each network takes an address or reads its public nodes (no switch since
/// the nodes rework), and an address is checked against the network's chain id before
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

    /// What the field types; a paste is checked at once.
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

    /// Aztec's node: checked for Aztec mainnet first. The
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
