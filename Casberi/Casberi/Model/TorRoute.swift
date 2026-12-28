import Foundation

/// **WHICH REQUESTS GO THROUGH TOR.**
///
/// Every request that names a wallet — yours or one you follow — is sent
/// through Tor, so no service learns where you are, and none can tell that
/// the wallets you look at belong to one person. The rule is read off
/// `NetworkReach`: an entry marked `throughTor` routes its hosts, except the
/// hosts measured refusing every Tor exit (`refusesTor`), which go direct and
/// are listed as such where the app states what it reaches. The Feed's apps
/// never go through Tor: a signed-in session met from a new exit every few
/// minutes reads as a hijacked account, and none of them carries an address.
///
/// One circuit per wallet: the isolation key is the wallet the request is
/// about (a call's owner word, else the first address it names), so two
/// wallets you follow never share an exit (Tor's
/// `IsolateSOCKSAuth`, keyed by the SOCKS username). A request naming no
/// address shares its host's circuit.
///
/// Not a setting and not optional: where Tor cannot
/// connect, the wallets stand on their last readings, stamped, and
/// nothing reads them another way.
enum TorRoute {

    enum Way: Equatable {
        /// Through Tor, on the circuit for this key.
        case tor(isolation: String)
        /// Not a wallet request, or Tor is not part of this build (the Mac).
        case direct
        /// A wallet host measured refusing every Tor exit; read directly and
        /// listed as such (`NetworkReach.Endpoint.refusesTor`).
        case refusesTor
    }

    /// Whether this build can run Tor at all. The release carries no Mac
    /// Catalyst slice (`Vendor/TorKit/Package.swift`), so the Mac reads
    /// directly and says so.
    static var available: Bool {
        #if canImport(TorShim)
        true
        #else
        false
        #endif
    }

    static func way(for request: URLRequest, service: String? = nil) -> Way {
        way(host: request.url?.host(), url: request.url?.absoluteString ?? "",
            body: request.httpBody, service: service)
    }

    /// The pure rule, for `tor-route-selftest.sh`.
    ///
    /// **A host two services share goes the way its CALLER's service goes
    /// (2026-11-01, user: "can't click to add").** `coins.llama.fi` is the
    /// Wallet's price backstop and the watchlist's prices alike, and the host
    /// lookup gives it to the Wallet, so a watchlist read waited on a Tor
    /// circuit, up to 60s twice, and its plus looked dead. A read whose
    /// caller names a service that is not routed and declares the host goes
    /// direct, unless its body names a wallet (an RPC's params): "Token
    /// prices" carries a token, a ticker or typed words, never an account.
    static func way(host: String?, url: String, body: Data?, service: String? = nil) -> Way {
        guard let host = host?.lowercased(), !host.isEmpty else { return .direct }
        if let service, let named = NetworkReach.endpoint(forService: service), !named.throughTor,
           named.hosts.contains(where: { NetworkReach.matches(host: host, declared: $0) }),
           isolationKey(url: "", body: body, host: host) == host {
            return .direct
        }
        guard let endpoint = endpoint(forHost: host), endpoint.throughTor else { return .direct }
        if endpoint.refusesTor.contains(where: { NetworkReach.matches(host: host, declared: $0) }) {
            return .refusesTor
        }
        guard available else { return .direct }
        return .tor(isolation: isolationKey(url: url, body: body, host: host))
    }

    /// Whether `host` may be read directly once Tor refused it
    /// (`NetworkReach.Endpoint.directWhenRefused`).
    ///
    /// **THE RELAYER'S DETAILS MAY; THE QUOTE AND THE RELAY NEVER (spec
    /// 2026-12-10 item 12, security review 2026-12-18).** The relayer's
    /// details name no one. A committed quote names the recipient and signs
    /// the fee the relay carries, and the relay is your private send: either
    /// posted from your IP ties the withdrawal to you.
    /// A path under `neverDirect` is not read around Tor whatever its host:
    /// Tor's refusal is the answer, and the move says so.
    static func fallsBack(host: String?, path: String = "") -> Bool {
        guard let host = host?.lowercased(), let endpoint = endpoint(forHost: host) else { return false }
        guard !neverDirect.contains(where: { path.lowercased().contains($0) }) else { return false }
        return endpoint.directWhenRefused.contains { NetworkReach.matches(host: host, declared: $0) }
    }

    /// Paths that never go around Tor: 0xBow's relay (`/v1/relay/…`, the
    /// send itself, its registration and its batches).
    /// And its committed quotes (`/v1/quote/…`, security review 2026-12-18):
    /// a quote with `commit: true` names the recipient, and its signed fee
    /// commitment rides into the relay, so a direct quote ties your IP to
    /// the withdrawal as surely as a direct relay.
    /// And the relayer's details (privacy pass 2026-12-18): they name no
    /// one, but read from your IP just before a withdrawal they tell 0xBow
    /// who is about to withdraw. The quote and relay already need Tor, so
    /// refusing these costs no withdrawal that could have happened.
    static let neverDirect = ["/v1/relay/", "/v1/quote/", "/v1/details"]

    /// Whether this request is one `neverDirect` keeps on Tor.
    static func isRelay(path: String) -> Bool {
        neverDirect.contains { path.lowercased().contains($0) }
    }

    /// The entry that owns `host`, longest declared host first — the
    /// receipts' own rule (`NetworkReach.service(forHost:)`).
    static func endpoint(forHost host: String) -> NetworkReach.Endpoint? {
        NetworkReach.service(forHost: host).flatMap(NetworkReach.endpoint(forService:))
    }

    /// The wallet the request is about — a call's owner word (`abiAddress`),
    /// else the first EVM address it names, or a Bitcoin one in the path —
    /// lowercased where case carries nothing; else the transaction whose hash
    /// it carries, in the body or the URL; else the host.
    static func isolationKey(url: String, body: Data?, host: String) -> String {
        let bodyText = body.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        // **THE OWNER, NOT THE TOKEN (spec 2026-12-10 item 8).** A token
        // read's first address is the token contract (`"to"`), so every
        // wallet asking USDC its balance shared one exit: your Safe and your
        // fresh receive addresses met at one IP. The wallet a call is about
        // is the first address-shaped ABI word in its calldata (12 zero bytes,
        // then 20 bytes), or a log filter's padded topic.
        if let owner = abiAddress(in: bodyText) { return owner }
        // Across is asked a fee with the token first, so its shared circuit
        // held your account, your receive addresses and a private send's
        // one-time sender together. The depositor is who asks.
        if let who = url.range(of: #"(?<=[?&]depositor=)0x[0-9a-fA-F]{40}(?![0-9a-fA-F])"#, options: .regularExpression) {
            return url[who].lowercased()
        }
        let text = url + " " + bodyText
        if let evm = text.range(of: #"0x[0-9a-fA-F]{40}(?![0-9a-fA-F])"#, options: .regularExpression) {
            return String(text[evm]).lowercased()
        }
        if let btc = url.range(of: #"/address/(bc1[02-9ac-hj-np-z]{8,87}|[13][1-9A-HJ-NP-Za-km-z]{25,34})"#,
                               options: .regularExpression) {
            return String(url[btc].dropFirst("/address/".count))
        }
        // A Solana wallet (security review 2026-12-18): Zerion's
        // `/wallets/<base58>/…` and an RPC call whose first param is the
        // address. Unkeyed, every followed Solana wallet shared one exit.
        if let sol = url.range(of: #"/wallets/[1-9A-HJ-NP-Za-km-z]{32,44}(?=[/?]|$)"#, options: .regularExpression) {
            return String(url[sol].dropFirst("/wallets/".count))
        }
        if let regex = try? NSRegularExpression(pattern: #""params"\s*:\s*\[\s*"([1-9A-HJ-NP-Za-km-z]{32,44})""#),
           let m = regex.firstMatch(in: bodyText, range: NSRange(bodyText.startIndex..., in: bodyText)),
           let r = Range(m.range(at: 1), in: bodyText) {
            return String(bodyText[r])
        }
        // **A TRANSACTION'S OWN CIRCUIT (privacy pass 2026-12-18).** A
        // receipt names no wallet, only its hash, so every receipt fell to
        // the host's circuit: a private withdrawal's and the public Safe's
        // left one exit, and the node could pair them. Keyed by the hash,
        // each transaction is asked about from its own.
        if let hash = bodyText.range(of: #"0x[0-9a-fA-F]{64}(?![0-9a-fA-F])"#, options: .regularExpression) {
            return "tx:" + bodyText[hash].lowercased()
        }
        // A hash in the address asked for: Safe's transactions and messages,
        // a Bitcoin transaction (written without `0x`). Unkeyed, two wallets'
        // transactions met at the host's exit. A CoW order's id carries its
        // owner after the hash, and goes on the owner's circuit.
        if let uid = url.range(of: #"0x[0-9a-fA-F]{112}(?![0-9a-fA-F])"#, options: .regularExpression) {
            return "0x" + url[uid].dropFirst(66).prefix(40).lowercased()
        }
        if let hash = url.range(of: #"(?<![0-9a-fA-F])[0-9a-fA-F]{64}(?![0-9a-fA-F])"#, options: .regularExpression) {
            return "tx:0x" + url[hash].lowercased()
        }
        return host
    }

    /// Whether a link names an account or a transaction: an explorer's page, a
    /// Safe's. A pasted link's page is read directly, so its site would learn
    /// which one your IP is looking at; such a page is never fetched
    /// (`LinkTitle`, `ProductMeta`) and the link keeps its address as its name.
    static func namesMoney(_ url: String) -> Bool {
        if isolationKey(url: url, body: nil, host: "") != "" { return true }
        if url.range(of: #"\bbc1[02-9ac-hj-np-z]{8,87}\b"#, options: .regularExpression) != nil { return true }
        // Base58 alone between slashes: a Solana account or transaction, an
        // old Bitcoin address. With a figure and a capital, so a word or a
        // page's hex id is not taken for one.
        return url.prefix { $0 != "?" && $0 != "#" }.split(separator: "/").contains {
            $0.range(of: #"^(?=.*[0-9])(?=.*[A-Z])([1-9A-HJ-NP-Za-km-z]{26,44}|[1-9A-HJ-NP-Za-km-z]{86,88})$"#,
                     options: .regularExpression) != nil
        }
    }

    /// The address a call is made from (`"from"` in its first param), for
    /// `PrivateRPC`: a one-time address's estimate names the contract it calls
    /// and maybe others in its data, and keyed on those, several one-time
    /// addresses met at one exit.
    static func sender(in params: [Any]) -> String? {
        guard let from = (params.first as? [String: Any])?["from"] as? String,
              from.range(of: "^0x[0-9a-fA-F]{40}$", options: .regularExpression) != nil else { return nil }
        return from.lowercased()
    }

    /// The first address an `eth_call`'s calldata (`"data"`/`"input"`) or a
    /// log filter's topic carries as an ABI word, lowercased; nil when none.
    /// A word whose first four address bytes are zero is a number, not an
    /// address (an amount, an index), and is passed over.
    static func abiAddress(in body: String) -> String? {
        guard !body.isEmpty else { return nil }
        let word = #"0{24}([0-9a-fA-F]{40})"#
        // Calldata: a selector, then 32-byte words.
        let calldata = #""(?:data|input)"\s*:\s*"0x[0-9a-fA-F]{8}((?:[0-9a-fA-F]{64})+)"#
        if let regex = try? NSRegularExpression(pattern: calldata) {
            let ns = body as NSString
            for match in regex.matches(in: body, range: NSRange(location: 0, length: ns.length)) {
                let words = ns.substring(with: match.range(at: 1))
                var index = words.startIndex
                while let end = words.index(index, offsetBy: 64, limitedBy: words.endIndex), index < end {
                    let w = String(words[index..<end])
                    if let address = owner(word: w, pattern: word) { return address }
                    index = end
                }
            }
        }
        // A log filter: `"topics":[sig, "0x000…<owner>"]`.
        if let regex = try? NSRegularExpression(pattern: #""0x(0{24}[0-9a-fA-F]{40})""#) {
            let ns = body as NSString
            for match in regex.matches(in: body, range: NSRange(location: 0, length: ns.length)) {
                if let address = owner(word: ns.substring(with: match.range(at: 1)), pattern: word) { return address }
            }
        }
        return nil
    }

    private static func owner(word: String, pattern: String) -> String? {
        guard word.count == 64, word.range(of: "^" + pattern + "$", options: .regularExpression) != nil else { return nil }
        let address = word.suffix(40)
        guard address.prefix(8) != "00000000" else { return nil }
        return "0x" + address.lowercased()
    }
}

/// When a host was last reached directly after Tor refused it, so the move
/// that used it can say "not through Tor" (the one fallback).
final class TorFallback: @unchecked Sendable {
    static let shared = TorFallback()
    private let lock = NSLock()
    private var at: [String: Date] = [:]

    func note(_ host: String) {
        lock.lock(); defer { lock.unlock() }
        at[host.lowercased()] = Date()
    }

    func happened(_ host: String, since: Date) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return (at[host.lowercased()] ?? .distantPast) >= since
    }

    /// When a relay (`TorRoute.neverDirect`) was refused by every circuit,
    /// so the move fails in those words rather than the engine's.
    private var relayRefusedAt: Date = .distantPast

    func relayRefused() {
        lock.lock(); defer { lock.unlock() }
        relayRefusedAt = Date()
    }

    func relayWasRefused(since: Date) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return relayRefusedAt >= since
    }
}
