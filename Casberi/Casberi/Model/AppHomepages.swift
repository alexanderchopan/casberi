import Foundation

/// THE SITE BEHIND EACH APP, for an account page's Website tile.
///
/// `derived` reads a domain off the hosts an app's
/// bridge reaches, and only when the host's label is the app's own name, so an
/// app read through another host draws no Website tile. This table names the
/// homepage outright.
///
/// **A DOOR, NEVER A REACH.** The tile opens the page in the in-app Safari
/// sheet or the Mac's browser: the browser makes that request,
/// never this app, which is `network-reach-audit.sh`'s own reasoning for its
/// setup doors. Nothing here is fetched; a host the app reads belongs in
/// `NetworkReach`, never here.
///
/// The apps that live on this device (Apple Wallet, Contacts) and
/// the ones with no public site of their own have no entry, and so no tile.
enum AppHomepages {
    /// Each catalogue app's own domain, the shortest when it has several.
    static let derived: [String: String] = {
        var hosts: [String: [String]] = [:]
        for endpoint in NetworkReach.endpoints { hosts[endpoint.service, default: []] += endpoint.hosts }
        var out: [String: String] = [:]
        for (domain, offer) in ServiceIdentity.domains(offers: BridgeCatalog.allOffers.map(\.name), hosts: hosts) {
            if let standing = out[offer], standing.count <= domain.count { continue }
            out[offer] = domain
        }
        return out
    }()

    static let domain: [String: String] = [
        "ENS": "ens.domains",
        "CardPointers": "cardpointers.com",
        "MetaMask Card": "metamask.io",
        "Plasma One": "plasma.to",
        "Acorns": "acorns.com",
        "Rocket Money": "rocketmoney.com",
        "Privy": "privy.io",
        "Tacit": "tacit.finance",
        "Wise": "wise.com",
        "SimpleFIN": "simplefin.org",
        "Coinbase": "coinbase.com",
        "Kraken": "kraken.com",
        "Binance": "binance.com",
        "Gemini Exchange": "gemini.com",
        "Safe": "safe.global",
        "ether.fi": "ether.fi",
        "ETHBEAT": "ethbeat.org",
        "Bitrefill": "bitrefill.com",
        "Privacy.com": "privacy.com",
        "App Store Connect": "appstoreconnect.apple.com",
        "Stripe": "stripe.com",
        "Polar": "polar.sh",
        "Dodo Payments": "dodopayments.com",
    ]

    /// The page to open, this table first, then the catalogue's derived
    /// domain (`siteByOffer`).
    static func url(for offer: String, derived: String?) -> URL? {
        guard let host = domain[offer] ?? derived else { return nil }
        return URL(string: "https://\(host)")
    }
}
