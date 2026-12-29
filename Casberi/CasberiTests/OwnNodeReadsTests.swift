import Foundation
import Testing
@testable import Casberi

/// A network you gave your own node reads from it and nothing else: ENS,
/// Privacy Pools, Railgun, the holdings proof and Base's Peer reads included,
/// not only your account's.
@MainActor
@Suite(.serialized)
struct OwnNodeReadsTests {
    static let ethereumNode = "https://own-eth.invalid"
    static let baseNode = "https://own-base.invalid"

    private func withNodes(_ body: () async -> Void) async {
        let kept = OwnNodeStore.settings
        OwnNodeStore.save(OwnNode.Settings(nodes: ["1": Self.ethereumNode, "8453": Self.baseNode]))
        await body()
        OwnNodeStore.save(kept)
    }

    @Test func theNodesAreYours() async {
        await withNodes {
            #expect(OwnNodeStore.nodes(for: 1, else: ["https://rpc.mevblocker.io"]) == [Self.ethereumNode])
            #expect(OwnNodeStore.nodes(for: 4663, else: ["https://public.example"]) == ["https://public.example"])
            #expect(OwnNodeStore.service(for: Self.ethereumNode + "/x", else: nil) == OwnNodeStore.service)
            #expect(OwnNodeStore.service(for: "https://rpc.mevblocker.io", else: "Wallet") == "Wallet")
            // Privacy Pools: its node is yours, and no standby beside it.
            #expect(PrivacyNetwork.ethereum.rpcUrl == Self.ethereumNode)
            #expect(PrivacyNetwork.ethereum.standbyRpcUrl == nil)
            #expect(PrivacyNetwork.ethereum.hosts.contains("own-eth.invalid"))
            #expect(!PrivacyNetwork.ethereum.hosts.contains("rpc.mevblocker.io"))
            #expect(!PrivacyNetwork.ethereum.hosts.contains("ethereum.publicnode.com"))
            #expect(PeerSendEngine.rpcUrl == Self.baseNode)
            #expect(RailgunEngine.declaredHosts.contains("own-eth.invalid"))
        }
        // Without one, the public nodes as before.
        let kept = OwnNodeStore.settings
        OwnNodeStore.save(OwnNode.Settings())
        #expect(PrivacyNetwork.ethereum.rpcUrl == PrivacyNetwork.publicEthereumNode)
        #expect(PrivacyNetwork.ethereum.standbyRpcUrl == "https://ethereum.publicnode.com")
        OwnNodeStore.save(kept)
    }

    /// ENS's payee read goes to your node, alone, as your node.
    @Test func ensAsksYourNode() async {
        await withNodes {
            let before = Self.count("own-eth.invalid")
            let answer = await WalletApprovals.ethCallAgreed(network: "eth-mainnet",
                                                             to: "0xce01f8eee7E479C928F8919abD53E553a36CeF67", data: "0x")
            if case .unreachable = answer {} else { Issue.record("an unreachable node of yours answered") }
            #expect(Self.count("own-eth.invalid") == before + 1)
            #expect(Self.entry("own-eth.invalid")?.service == OwnNodeStore.service)
            // The approvals' and receipts' reads too.
            _ = await WalletApprovals.rpcRead(network: "eth-mainnet", method: "eth_blockNumber", params: [])
            #expect(Self.count("own-eth.invalid") == before + 2)
            _ = await WalletApprovals.rpcRead(network: "base-mainnet", method: "eth_blockNumber", params: [])
            #expect(Self.count("own-base.invalid") >= 1)
        }
    }

    private static func entry(_ host: String) -> NetworkLedger.Entry? {
        NetworkLedger.shared.snapshot().first { $0.host == host }
    }
    private static func count(_ host: String) -> Int { entry(host)?.count ?? 0 }
}
