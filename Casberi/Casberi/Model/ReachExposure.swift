import Foundation

/// **Who sees what (2026-12-09).** "What this app reaches" grouped every
/// service by category and sorted it by request count, which answers nothing
/// a person asks. The page now groups by EXPOSURE, read off the registry so
/// it can never drift from what the app does:
///
/// - **Refuse Tor**: a host a Tor service reads directly, because it turns
///   away every Tor exit (`refusesTor`), or only when Tor is refused
///   (`directWhenRefused`, 0xBow's relayer). The exceptions lead: the page
///   exists for them.
/// - **See your IP**: a Wallet or always-on service outside Tor, each one
///   carrying nothing that names you (`address-route-audit.py` holds the
///   Wallet half to its written exceptions).
/// - **Through Tor**: the quiet majority.
/// - **Your apps**: a connected seat's own API. It sees your IP, as its own
///   app would.
enum ReachExposure {
    enum Group: CaseIterable { case direct, ip, tor, apps }

    static func group(_ endpoint: NetworkReach.Endpoint) -> Group {
        if endpoint.throughTor { return .tor }
        switch endpoint.reach {
        case .always: return .ip
        case .whenConnected(let bridge): return bridge == "Wallet" ? .ip : .apps
        }
    }

    /// One host a Tor service reads directly, named as a person knows it.
    struct Direct: Identifiable, Equatable {
        let name: String
        let hosts: [String]
        let services: [String]
        /// false: directly only when every Tor circuit was refused.
        let always: Bool
        var id: String { name }
    }

    /// Every directly-read host, folded by the name it goes by, the ones
    /// that always refuse Tor first.
    static func direct(_ endpoints: [NetworkReach.Endpoint] = NetworkReach.endpoints) -> [Direct] {
        var order: [String] = []
        var hosts: [String: [String]] = [:]
        var services: [String: [String]] = [:]
        var always: [String: Bool] = [:]
        func add(_ host: String, _ service: String, refuses: Bool) {
            let name = hostName(host)
            if hosts[name] == nil { order.append(name) }
            if !hosts[name, default: []].contains(host) { hosts[name, default: []].append(host) }
            if !services[name, default: []].contains(service) { services[name, default: []].append(service) }
            always[name] = (always[name] ?? false) || refuses
        }
        for endpoint in endpoints where endpoint.throughTor {
            for host in endpoint.refusesTor { add(host, endpoint.service, refuses: true) }
            for host in endpoint.directWhenRefused { add(host, endpoint.service, refuses: false) }
        }
        let all = order.map { Direct(name: $0, hosts: hosts[$0] ?? [], services: services[$0] ?? [],
                                     always: always[$0] ?? false) }
        return all.filter(\.always) + all.filter { !$0.always }
    }

    /// The name a host goes by. An unnamed host stands as itself.
    static func hostName(_ host: String) -> String {
        if host.hasSuffix("tenderly.co") { return "Tenderly" }
        if host.hasSuffix("optimism.io") { return "Optimism" }
        if host.hasSuffix("geckoterminal.com") { return "GeckoTerminal" }
        if host.contains("gnosis") { return "Gnosis" }
        if host.hasSuffix("thirdweb.com") { return "thirdweb" }
        if host.hasSuffix("relay.link") { return "Relay" }
        if host.hasSuffix("bitrefill.com") { return "Bitrefill" }
        if host.hasPrefix("relayer-v2-") { return "0xBow relayer" }
        return host
    }

    /// What a directly-read host learns besides your IP.
    static func learns(direct name: String) -> String? {
        switch name {
        case "0xBow relayer": String(localized: "A send's payee, never your address")
        case "Relay": String(localized: "Your address and the swap")
        case "Bitrefill": String(localized: "Your address and the purchase")
        case "GeckoTerminal": String(localized: "A token's price")
        case "Gnosis": String(localized: "A Safe's transaction")
        case "Tenderly", "Optimism", "thirdweb": String(localized: "The addresses it's asked about")
        default: nil
        }
    }

    /// What a service learns, in a few words: the row's grey line.
    static func learns(service: String) -> String? {
        switch service {
        case "Wallet": String(localized: "Your wallets' activity")
        case "World ID": String(localized: "Verification")
        case "Wallet names": String(localized: "Names you look up")
        case "Aztec staking": String(localized: "A sequencer's address")
        case "Your Aztec account": String(localized: "Your reads")
        case "Shield bridge": String(localized: "Address, amounts")
        case "Human Passport": String(localized: "Your address")
        case "Wallet DeFi & Safe": String(localized: "Your positions")
        case "Privacy Pools": String(localized: "Your deposits")
        case "Privacy Pools engine": String(localized: "Private reads")
        case "Wallet check": String(localized: "Balances to prove")
        case "Railgun": String(localized: "Money in and out")
        case "Tacit engine": String(localized: "Notes, not you")
        case "Tacit rewards": String(localized: "Your co-signer's address")
        case "Railgun screening": String(localized: "Commitments")
        case "Railgun broadcasters": String(localized: "An encrypted send")
        case "Peer": String(localized: "Your Peer trades")
        case "Peer engine": String(localized: "A payee's handle")
        case "Your account": String(localized: "Reads and sends")
        case "Chain verification": String(localized: "Blocks to prove")
        case "Move's checks": String(localized: "Who you're paying")
        case "Bitrefill checkout": String(localized: "Your address, a purchase")
        case "Gnosis Chain": String(localized: "A Safe's transaction")
        case "Plasma One": String(localized: "Daily total")
        case "MetaMask Card", "ether.fi Cash": String(localized: "Card spending")
        case "ether.fi": String(localized: "Unstake requests")
        case "Bitcoin": String(localized: "Your addresses")
        case "Nymis": String(localized: "An address, on a tap")
        case "ENS": String(localized: "Names you follow")
        case "Saved links": String(localized: "The page you saved")
        case "Link previews": String(localized: "The link you saved")
        case "App Store": String(localized: "Casberi's app id")
        case "Maps": String(localized: "The place you tapped")
        case "YouTube player": String(localized: "The video you play")
        case "Walletbeat scan": String(localized: "Wallet names")
        case "ETHBEAT scan": String(localized: "Nothing about you")
        case "Connect a wallet": String(localized: "Only on your tap")
        case "Aztec proving parameters", "Privacy Pools circuits": String(localized: "Public files")
        case "Railgun engine": String(localized: "The pool, not you")
        case "Token prices": String(localized: "A token's price")
        case "Exchange rates": String(localized: "A currency pair")
        case "Your own node": String(localized: "Your address")
        default: nil
        }
    }

    /// The brand a row wears, when its service is a brand's part.
    static func brand(_ name: String) -> String {
        switch name {
        case "0xBow relayer", "Privacy Pools engine", "Privacy Pools circuits": "Privacy Pools"
        case "Railgun engine", "Railgun screening", "Railgun broadcasters": "Railgun"
        case "Tacit engine", "Tacit rewards": "Tacit"
        case "Your Aztec account", "Aztec staking", "Aztec proving parameters": "Aztec"
        case "Peer engine": "Peer"
        case "Bitrefill checkout": "Bitrefill"
        case "Walletbeat scan": "Walletbeat"
        case "ETHBEAT scan": "ETHBEAT"
        default: name
        }
    }
}
