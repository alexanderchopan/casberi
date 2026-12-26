import Foundation
import P256K

/// **YOUR CLAIM LINKS (docs/specs/claim-links-spec.md).** The links this
/// phone made, what became of each, and the one move the phone makes with a
/// link's key: taking it back to your account.
///
/// - **Booked before the send.** Send's "Anyone, with a link" books a key
///   (`make`) and pays its address; just before the send it is checked
///   unused on Ethereum and Base (`ready`), so no two links ever share a key.
/// - **Read while it waits** (`look`): a link is waiting once its address
///   holds ETH, and settled once its key has sent a transaction. Settled by
///   someone else is claimed, and you are told.
/// - **Taken back** (`takeBack`): the whole link less its gas, to your own
///   account on the link's network, signed here (`FreshTx.Tx(linkBack:)`).
///   A USDC link's USDC goes first, then the ETH its gas left.
/// - **The link itself is never stored.** It is derived from the private
///   root each time it is shown, so the book holds addresses and counters
///   only, and a new phone walks the keys back (`restore`).
@MainActor @Observable
final class ClaimLinks {
    static let shared = ClaimLinks()

    enum Failure: Error, Equatable { case noRoot, curve, used, nothingToMove, refused(String) }

    private static let bookKey = "claimLinks.book.v1"
    private static let restoredKey = "claimLinks.restored.v1"

    private(set) var links: [ClaimLink.Link]

    private init() {
        links = UserDefaults.standard.data(forKey: Self.bookKey)
            .flatMap { try? JSONDecoder().decode([ClaimLink.Link].self, from: $0) } ?? []
    }

    private func keep() {
        guard let data = try? JSONEncoder().encode(links) else { return }
        DefaultsWrite.set(data, forKey: Self.bookKey)
    }

    private func update(_ id: String, _ change: (inout ClaimLink.Link) -> Void) {
        guard let i = links.firstIndex(where: { $0.id == id }) else { return }
        change(&links[i])
        keep()
    }

    /// Links someone could still claim, newest first.
    var waiting: [ClaimLink.Link] {
        links.filter { $0.state == .waiting }.sorted { $0.made > $1.made }
    }

    static func isLink(_ address: String) -> Bool {
        shared.links.contains { $0.address.lowercased() == address.lowercased() }
    }

    // MARK: - Keys

    /// Link `index`'s key bytes under private root `root`.
    private static func keyBytes(_ index: UInt32, root: String) throws -> [UInt8] {
        guard var privateRoot = PrivateRootKey.root(root) else { throw Failure.noRoot }
        defer { for i in privateRoot.indices { privateRoot[i] = 0 } }
        guard var links = PrivateRoot.derive(privateRoot, .claimLinks) else { throw Failure.curve }
        defer { for i in links.indices { links[i] = 0 } }
        guard let k = FreshAddress.key(root: links, index: index) else { throw Failure.curve }
        return k
    }

    private static func key(_ index: UInt32, root: String) throws -> P256K.Recovery.PrivateKey {
        var k = try keyBytes(index, root: root)
        defer { for i in k.indices { k[i] = 0 } }
        return try P256K.Recovery.PrivateKey(dataRepresentation: Data(k), format: .uncompressed)
    }

    private static func address(_ index: UInt32, root: String) throws -> String {
        let k = try key(index, root: root)
        guard let made = SignerKey.ethereumAddress(uncompressedPublicKey: [UInt8](k.publicKey.dataRepresentation)) else {
            throw Failure.curve
        }
        return made
    }

    /// The link to share, derived now; nil without the root it was made under.
    func url(_ link: ClaimLink.Link) -> String? {
        guard var k = try? Self.keyBytes(link.index, root: link.root) else { return nil }
        defer { for i in k.indices { k[i] = 0 } }
        // Its address is the key's, or this is not the link that was paid.
        guard (try? Self.address(link.index, root: link.root))?.lowercased() == link.address.lowercased() else { return nil }
        return ClaimLink.url(chainId: link.chainId, key: k)
    }

    // MARK: - Making one

    /// The link Send pays: the newest one booked and never sent, else a new
    /// counter past every one this phone knows.
    func make() throws -> ClaimLink.Link {
        if let unsent = links.last(where: { $0.state == .made && $0.sent == nil }) { return unsent }
        guard let root = PrivateRootKey.currentID else { throw Failure.noRoot }
        let index = (links.filter { $0.root == root }.map(\.index).max().map { $0 + 1 }) ?? 0
        let link = ClaimLink.Link(index: index, chainId: 1, address: try Self.address(index, root: root), root: root, made: .now)
        links.append(link)
        keep()
        NSLog("claimLinks| made | %u | %@", index, AddressTail.short(link.address))
        return link
    }

    /// Just before the send: `link` checked unused on both networks, or the
    /// next unused one booked in its place; marked sent on `chainId`, holding
    /// `token` ("USDC", or nil for ETH).
    func ready(_ link: ClaimLink.Link, on chainId: Int, token: String? = nil) async throws -> ClaimLink.Link {
        var link = link
        for _ in 0..<10 {
            if try await !Self.used(link.address) {
                update(link.id) { $0.sent = .now; $0.chainId = chainId; $0.token = token }
                return links.first { $0.id == link.id } ?? link
            }
            NSLog("claimLinks| used already | %u", link.index)
            links.removeAll { $0.id == link.id }
            let next = ClaimLink.Link(index: link.index + 1, chainId: chainId, address: try Self.address(link.index + 1, root: link.root),
                                      root: link.root, made: .now)
            links.append(next)
            keep()
            link = next
        }
        throw Failure.used
    }

    /// A send that failed before anything left: the link may be paid again.
    func unsent(_ link: ClaimLink.Link) {
        update(link.id) { $0.sent = nil }
    }

    /// A USDC link whose gas went and whose USDC did not: it holds ETH, and
    /// is shown, read and taken back as an ETH link.
    func gasOnly(_ link: ClaimLink.Link) {
        update(link.id) { $0.token = nil }
        NSLog("claimLinks| gas only | %u", link.index)
    }

    /// Whether anything ever reached or left `address` on either network.
    private static func used(_ address: String) async throws -> Bool {
        for chainId in ClaimLink.networks.map(\.chainId) {
            let (nonce, balance) = try await read(address, on: chainId)
            if nonce != "0" || balance != "0" { return true }
            if try await read(address, on: chainId, token: "USDC").balance != "0" { return true }
        }
        return false
    }

    // MARK: - Reading

    /// A network's node: Ethereum through the private money node, Base
    /// through your account's first.
    static func call(_ chainId: Int, _ method: String, _ params: [Any]) async throws -> Any {
        if chainId == 1 { return try await PrivateRPC.call(PrivacyNetwork.ethereum, method, params) }
        guard let network = YourAccountOp.networks.first(where: { $0.chainId == chainId }), let node = network.rpcs.first else {
            throw Failure.refused("no node")
        }
        return try await PrivateRPC.call(at: node, named: network.name, method, params)
    }

    static func decimal(_ chainId: Int, _ method: String, _ params: [Any]) async throws -> String {
        PrivateMoney.decimal(hex: try await call(chainId, method, params) as? String ?? "0x0")
    }

    /// The address's nonce and balance at the latest block, decimal: of
    /// ETH, or of `token` ("USDC") in its base units.
    static func read(_ address: String, on chainId: Int, token: String? = nil) async throws -> (nonce: String, balance: String) {
        async let nonce = decimal(chainId, "eth_getTransactionCount", [address, "latest"])
        if token != nil {
            async let held = tokenBalance(address, on: chainId)
            return try await (nonce, held)
        }
        async let balance = decimal(chainId, "eth_getBalance", [address, "latest"])
        return try await (nonce, balance)
    }

    /// `address`'s USDC on `chainId`, base units.
    static func tokenBalance(_ address: String, on chainId: Int) async throws -> String {
        guard let usdc = ClaimLink.dollars[chainId] else { throw Failure.refused("no USDC there") }
        let data = "0x70a08231" + String(repeating: "0", count: 24) + address.dropFirst(2).lowercased()
        let raw = try await call(chainId, "eth_call", [["to": usdc, "data": data], "latest"]) as? String ?? "0x0"
        return PrivateMoney.decimal(hex: raw == "0x" ? "0x0" : raw)
    }

    /// One read of every link still worth reading; a link someone claimed
    /// is said once, as a notification while you are away.
    func look() async {
        // The demo reads nothing of your own links.
        guard !YourAccountDemo.isOn else { return }
        if links.isEmpty { await restore() }
        let now = Date()
        for link in links where ClaimLink.reads(link, now: now) {
            guard let (nonce, balance) = try? await Self.read(link.address, on: link.chainId, token: link.token) else { continue }
            let state = ClaimLink.next(link, nonce: nonce, balance: balance, now: now)
            if state == link.state, state != .waiting || balance == link.held { continue }
            update(link.id) { l in
                l.state = state
                if state == .waiting { l.held = balance }
                if state == .claimed || state == .back { l.settled = .now }
            }
            NSLog("claimLinks| %@ | %u | %@ wei", state.rawValue, link.index, balance)
            if state == .claimed {
                let figure = PrivateMoney.figure(link.held ?? "0", decimals: link.decimals, symbol: link.symbol)
                await Notifications.outcome(.moveArrived, id: "claimlink:" + link.id, place: String(localized: "Link"),
                                            body: String(localized: "Your link of \(figure) was claimed"))
            }
        }
    }

    /// **A NEW PHONE FINDS ITS LINKS.** Once per phone with an empty book:
    /// the current root's links walked from 0 until three in a row were
    /// never used; each used one is booked, its state read by `look`.
    private func restore() async {
        guard UserDefaults.standard.data(forKey: Self.restoredKey) == nil, let root = PrivateRootKey.currentID else { return }
        var index: UInt32 = 0, unused = 0
        var found: [ClaimLink.Link] = []
        while unused < 3, index < 200 {
            guard let address = try? Self.address(index, root: root) else { return }
            var usedOn: Int?
            for chainId in ClaimLink.networks.map(\.chainId) {
                guard let (nonce, balance) = try? await Self.read(address, on: chainId) else { return }
                if nonce != "0" || balance != "0" { usedOn = chainId; break }
            }
            if let chainId = usedOn {
                unused = 0
                // Holding USDC, it is a USDC link.
                let usdc = (try? await Self.read(address, on: chainId, token: "USDC").balance).map { $0 != "0" } ?? false
                found.append(ClaimLink.Link(index: index, chainId: chainId, address: address, root: root, made: .now, sent: .now,
                                            token: usdc ? "USDC" : nil))
            } else {
                unused += 1
            }
            index += 1
        }
        links = found
        keep()
        DefaultsWrite.set(Data([1]), forKey: Self.restoredKey)
        NSLog("claimLinks| restored | %d", found.count)
    }

    // MARK: - Taking it back

    /// Sends what `link` holds, less its gas, to your account on its network:
    /// a USDC link's USDC first (nonce 0), then the ETH its gas left (nonce
    /// 1), both sent at once. Returns the first transaction's hash.
    func takeBack(_ link: ClaimLink.Link) async throws -> String {
        guard let account = YourAccountKey.address else { throw Failure.noRoot }
        let (nonce, _) = try await Self.read(link.address, on: link.chainId)
        guard nonce == "0" else {
            update(link.id) { $0.state = $0.backTx == nil ? .claimed : .back; $0.settled = .now }
            throw Failure.used
        }
        let k = try Self.key(link.index, root: link.root)
        do {
            let first = try await Self.sweep(key: k, address: link.address, chainId: link.chainId, token: link.token,
                                              account: account, nonce: 0) { hash in self.update(link.id) { $0.backTx = hash } }
            // Back once its network shows it, not once it was sent: one that
            // never lands stays a link you can take back. `look` asks on.
            for _ in 0..<20 {
                if let now = try? await Self.read(link.address, on: link.chainId), now.nonce != "0" {
                    update(link.id) { $0.state = .back; $0.settled = .now }
                    break
                }
                try? await Task.sleep(for: .seconds(3))
            }
            NSLog("claimLinks| back | %u | %@", link.index, first)
            return first
        } catch {
            update(link.id) { $0.backTx = nil }
            throw error
        }
    }

    /// **THE WAY HOME, FOR ANY LINK'S KEY.** What `address` holds on
    /// `chainId`, less its gas, to `account` (your own account): its USDC
    /// first when `token` is "USDC", then the ETH its gas left, at nonces
    /// `nonce` and up, sent at once. `kept` hears the first hash before it
    /// goes. Your own links' take-back and a received link's claim to your
    /// public account (`ClaimReceived`) both run here.
    static func sweep(key k: P256K.Recovery.PrivateKey, address: String, chainId: Int, token: String?, account: String,
                      nonce base: Int, kept: (String) -> Void) async throws -> String {
        let (_, balance) = try await read(address, on: chainId)
        let priceRaw = try await decimal(chainId, "eth_gasPrice", [])
        let tipRaw = (try? await decimal(chainId, "eth_maxPriorityFeePerGas", [])) ?? "0"
        let fees = TestnetTx.fees(gasPrice: UInt64(priceRaw) ?? 0, tip: UInt64(tipRaw) ?? 0)
        var l1 = "0"
        if chainId != 1 {
            let raw = try await call(chainId, "eth_call", [["to": ClaimLink.gasOracle, "data": ClaimLink.l1FeeCall], "latest"]) as? String ?? "0x0"
            l1 = PrivateMoney.decimal(hex: raw)
        }
        // The moves home, in nonce order: (to, data, value, gas).
        var moves: [(to: String?, data: String, value: String, gas: Int)] = []
        var eth = balance
        if token != nil, let usdc = ClaimLink.dollars[chainId] {
            let held = try await tokenBalance(address, on: chainId)
            if held != "0" {
                guard let data = FreshTx.transferData(to: account, amount: held) else { throw Failure.curve }
                let estimate = try await decimal(chainId, "eth_estimateGas", [["from": address, "to": usdc, "data": data]])
                guard let estimated = Int(estimate), estimated > 0, estimated <= ClaimLink.tokenGasCap else { throw Failure.refused("no gas estimate") }
                let gas = min(estimated * 12 / 10 + 1, ClaimLink.tokenGasCap)
                // Its gas is the link's ETH; without enough, nothing moves.
                guard let left = ClaimLink.afterToken(eth: balance, gas: gas, maxFee: String(fees.maxFee), l1Fee: l1) else {
                    throw Failure.nothingToMove
                }
                moves.append((usdc, data, "0x0", gas))
                eth = left
            }
        }
        // The ETH, estimated to your account (a Safe's `receive` runs) and held to the cap.
        let estimate = try await decimal(chainId, "eth_estimateGas", [["from": address, "to": account, "value": "0x1"]])
        guard let estimated = Int(estimate), estimated > 0 else { throw Failure.refused("no gas estimate") }
        let gas = min(estimated * 12 / 10 + 1, ClaimLink.transferGasCap)
        if let value = ClaimLink.sendable(balance: eth, gas: gas, maxFee: String(fees.maxFee), l1Fee: l1), let hexValue = PrivateMoney.hex(value) {
            moves.append((nil, "0x", hexValue, gas))
        }
        guard !moves.isEmpty else { throw Failure.nothingToMove }
        guard SignerKey.ethereumAddress(uncompressedPublicKey: [UInt8](k.publicKey.dataRepresentation))?.lowercased() == address.lowercased() else {
            throw Failure.curve
        }
        var first: String?
        for (n, move) in moves.enumerated() {
            guard let tx = FreshTx.Tx(linkBack: account, chainId: chainId, nonce: "0x" + String(base + n, radix: 16),
                                      maxPriorityFeePerGas: "0x" + String(fees.tip, radix: 16),
                                      maxFeePerGas: "0x" + String(fees.maxFee, radix: 16),
                                      gas: "0x" + String(move.gas, radix: 16), to: move.to, value: move.value, data: move.data)
            else { throw Failure.refused("not a link's way home") }
            do {
                // Kept before it goes: a look that finds the nonce moved knows it was this phone.
                let hash = try await send(tx, key: k, address: address, chainId: chainId) { if first == nil { first = $0; kept($0) } }
                _ = hash
            } catch {
                // The first went and the rest did not: it is back, less what stayed.
                if n == 0 { throw error }
                NSLog("claimLinks| home, the rest stayed | %@", String(describing: error))
                break
            }
        }
        return first ?? ""
    }

    /// Signs `tx` with a link's key and sends it through the link's own Tor
    /// circuit. The key is checked to be `address`'s first; `kept` hears the
    /// hash before it goes. Returns the hash.
    static func send(_ tx: FreshTx.Tx, key k: P256K.Recovery.PrivateKey, address: String, chainId: Int,
                     kept: (String) -> Void = { _ in }) async throws -> String {
        guard SignerKey.ethereumAddress(uncompressedPublicKey: [UInt8](k.publicKey.dataRepresentation))?.lowercased() == address.lowercased() else {
            throw Failure.curve
        }
        let compact = try k.signature(for: HashDigest(tx.signingHash)).compactRepresentation
        let rs = [UInt8](compact.signature)
        guard rs.count == 64, let raw = tx.signed(yParity: Int(compact.recoveryId), r: Array(rs[0..<32]), s: Array(rs[32..<64])) else {
            throw Failure.curve
        }
        let hash = "0x" + Keccak256.hexString(Keccak256.hash(raw))
        kept(hash)
        do {
            _ = try await IngestSupport.$torIsolation.withValue(address.lowercased()) {
                try await call(chainId, "eth_sendRawTransaction", [TestnetTx.hex(raw)])
            }
        } catch FreshSigner.Failure.refused(let why) where why.lowercased().contains("already known") {
        }
        return hash
    }

    #if DEBUG
    /// `-claimLinkSample eth|usdc`: a link booked under this phone's root and
    /// marked waiting with a made-up figure. Nothing is sent; `look` finds it
    /// empty and leaves it waiting. Returns its id.
    func sample(usdc: Bool) -> String? {
        guard (try? PrivateRootKey.ensure()) != nil, let made = try? make() else { return nil }
        update(made.id) { l in
            l.state = .waiting
            l.sent = .now
            l.token = usdc ? "USDC" : nil
            l.held = usdc ? "25000000" : "10000000000000000"
        }
        NSLog("claimLinks| sample | %@ | %@", usdc ? "USDC" : "ETH", AddressTail.short(made.address))
        return made.id
    }
    #endif

    static func words(_ error: Error) -> String {
        switch error as? Failure {
        case .used: String(localized: "This link was already claimed")
        case .nothingToMove: String(localized: "Too little is left to pay its gas")
        case .noRoot: String(localized: "This link was made under another private account")
        default: String(localized: "It didn't go. Try again in a minute.")
        }
    }
}
