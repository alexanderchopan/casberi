import Foundation

/// **WITH YOUR OWN NODE, THE AMOUNTS ARE YOUR NODE'S (user, 2026-12-09).**
/// A node can't list which tokens an address holds, so Zerion and Alchemy
/// still say WHICH tokens; every amount on a network you set a node for is
/// then read again from that node (`YourAccountChain.rpc`, which sends that
/// network's reads to your node alone, and proves Ethereum's through
/// Helios), and the price stays the provider's. Home says so in one line.
///
/// A token your node did not answer for keeps the provider's amount; the
/// line names only the networks where every amount was your node's.
enum OwnNodeAmounts {
    /// The Wallet's network names for the account's networks, which are the
    /// ones a node can be set for (`YourAccountOp.networks`).
    static let networks: [String: Int] = ["eth-mainnet": 1, "base-mainnet": 8453, "robinhood-mainnet": 4663]

    /// The network a holding is on, when your node is set for it.
    static func node(for network: String) -> YourAccountOp.Network? {
        guard let id = networks[network], OwnNodeStore.settings.address(for: id) != nil else { return nil }
        return YourAccountOp.networks.first { $0.chainId == id }
    }

    /// Base units over `decimals`, as a figure. Pure.
    static func amount(units: String, decimals: Int) -> Double? {
        guard let raw = Decimal(string: units), (0...36).contains(decimals) else { return nil }
        let value = raw / pow(Decimal(10), decimals)
        let out = NSDecimalNumber(decimal: value).doubleValue
        return out.isFinite ? out : nil
    }

    private actor Decimals {
        var known: [String: Int] = [:]
        func get(_ key: String) -> Int? { known[key] }
        func set(_ key: String, _ value: Int) { known[key] = value }
    }
    private static let decimals = Decimals()

    /// What `owner` holds of `contract` (nil: the network's own ETH) on
    /// `net`, read from your node; nil when it did not answer.
    static func read(_ net: YourAccountOp.Network, contract: String?, owner: String) async -> Double? {
        guard let contract else {
            guard let units = await YourAccountChain.balance(net, YourAccountOp.eth, of: owner) else { return nil }
            return amount(units: units, decimals: 18)
        }
        let key = "\(net.chainId):\(contract.lowercased())"
        var places = await decimals.get(key)
        if places == nil {
            guard let hex = try? await YourAccountChain.ethCall(net, to: contract, data: YourAccount.sel("decimals()")),
                  let text = YourAccountOp.decimal(hexQuantity: hex.count > 2 ? hex : "0x0"), let n = Int(text) else { return nil }
            await decimals.set(key, n)
            places = n
        }
        let token = YourAccountOp.Token(symbol: "", decimals: places ?? 18, contract: contract)
        guard let units = await YourAccountChain.balance(net, token, of: owner) else { return nil }
        return amount(units: units, decimals: places ?? 18)
    }

    /// The networks whose amounts were all your node's on the last read.
    @MainActor static var fromNode: Set<String> = []

    /// Those networks by name, A–Z ("Base and Ethereum"); nil for none.
    @MainActor static var namesFromNode: String? {
        let names = YourAccountOp.networks
            .filter { net in fromNode.contains { networks[$0] == net.chainId } }
            .map(\.name).sorted()
        return names.isEmpty ? nil : ListFormatter.localizedString(byJoining: names)
    }
}
