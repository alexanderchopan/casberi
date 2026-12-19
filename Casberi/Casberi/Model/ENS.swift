import Foundation

/// ENS resolution (2026-07-09) — the wallet field invites "0x… or ENS", but
/// Alchemy's Transfers and Portfolio APIs only accept a hex `0x` address, so a
/// watched ENS name (vitalik.eth) silently returned nothing. This resolves a
/// name to its address through a public ENS resolver — the same shape as every
/// other read the app makes: public data, no key, no account, nothing about the
/// person leaves the device but the (public) name they're looking up.
enum ENS {

    /// True when the string is already a hex address (no resolution needed).
    static func isHexAddress(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard t.hasPrefix("0x"), t.count == 42 else { return false }
        return t.dropFirst(2).allSatisfy { $0.isHexDigit }
    }

    /// True when the string looks like an ENS name worth resolving (has a dot,
    /// isn't already hex) — `.eth`, `.box`, and the other ENS TLDs.
    static func looksLikeName(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.contains(".") && !t.lowercased().hasPrefix("0x") && !isDisguised(t)
    }

    /// A name made to read as another (security review 2026-12-18): an
    /// invisible or direction-changing character, or a label mixing Latin
    /// with Greek or Cyrillic (`vіtalik.eth` with a Cyrillic і). Such a name
    /// is no name to pay; it never resolves, so Move never shows it.
    static func isDisguised(_ name: String) -> Bool {
        for label in name.split(separator: ".") {
            var latin = false, other = false
            for u in label.unicodeScalars {
                // Invisible or direction-changing marks; the joiner and the
                // variation selector inside an emoji (❤️, 👨‍👩‍👧) are kept.
                if [0x200B, 0x200C, 0x200E, 0x200F, 0x2060, 0xFEFF, 0x061C].contains(u.value)
                    || (0x202A...0x202E).contains(u.value) || (0x2066...0x2069).contains(u.value) { return true }
                guard u.properties.isAlphabetic else { continue }
                switch u.value {
                case 0x41...0x5A, 0x61...0x7A, 0xC0...0x2AF, 0x1E00...0x1EFF: latin = true
                case 0x370...0x3FF, 0x400...0x52F, 0x530...0x58F, 0x13A0...0x13FF, 0x1F00...0x1FFF: other = true
                default: break
                }
            }
            if latin && other { return true }
        }
        return false
    }

    /// Resolves an ENS name to its `0x` address, or nil (not a name, no record,
    /// or the resolver was unreachable). A no-op for input that's already hex.
    ///
    /// THE DEMO REACHES NOTHING (2026-08-15) — gated HERE, at the function that
    /// does the read, the same pattern `WalletIngest.holdings()` already uses.
    /// It was not: `WalletScreen.onAppear` calls `WalletStore.loadAvatars()`
    /// directly, bypassing `BridgeRefresh`'s demo early-return entirely, and
    /// nothing downstream caught it — `verify.sh`'s "Demo reaches nothing"
    /// check found `api.ensideas.com` reached for the demo's fabricated
    /// address, once its own false-positive noise (a dirty NetworkLedger) was
    /// fixed the same day. A gate on the one caller would leave every future
    /// caller exposed to the same miss; gating the three functions here closes
    /// it structurally.
    ///
    /// **web3.bio alone (prd §916; the ensideas fallback deleted by §1573).**
    /// web3.bio answers Basenames and Linea names, and its records are what
    /// `NameResolve.primaryNames` reads for the linked Lens/Base rows — so the
    /// forward check §599 requires runs against the same service that made
    /// the claim. ensideas was the fallback until ENSv2 activated
    /// (2026-10-27): it answers ENS's own test name `ur.integration-tests.eth`
    /// with `0x1111…`, the outdated-resolver answer, where web3.bio answers
    /// the current `0x2222…`. A fallback that can name the WRONG address is
    /// worse than none, so an outage now resolves nothing.
    ///
    /// **On chain first (prd §1629).** web3.bio itself began answering
    /// `0x1111…` on 2026-10-29, so a name is read through ENS's Universal
    /// Resolver (`ENSName.Universal`) on the Ethereum nodes the `.wei` names
    /// use. A gateway name, which the resolver answers with `OffchainLookup`,
    /// is read on chain where it lives: a Basename on Base (`basename`).
    /// Any other gateway name (Linea, cb.id) resolves nothing since the
    /// security review of 2026-12-18 — web3.bio's one unverified answer is
    /// not an address a payment goes to. No node answering resolves nothing.
    static func resolve(_ raw: String) async -> String? {
        guard !DemoMode.isActive else { return nil }
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard looksLikeName(name), let data = ENSName.Universal.calldata(for: name) else { return nil }
        let answer: ENSName.Universal.Answer
        switch await WalletApprovals.ethCallKeepingRevert(network: "eth-mainnet",
                                                          to: ENSName.Universal.address, data: data) {
        case .result(let hex):         answer = ENSName.Universal.answer(result: hex)
        case .reverted(let data):      answer = ENSName.Universal.answer(revertData: data)
        case .unreachable:             answer = .unreadable
        }
        switch answer {
        case .address(let hex): return hex
        case .noAddress, .unreadable: return nil
        case .offchain:
            // **A GATEWAY NAME IS READ WHERE IT LIVES (security review
            // 2026-12-18).** A Basename is read from Base's own registry and
            // resolver; web3.bio's single answer, unverified, could send a
            // payment anywhere. A gateway name that cannot be read on chain
            // resolves nothing.
            return await basename(name)
        }
    }

    /// Basenames' registry and its L2 resolver on Base.
    static let baseRegistry = "0xb94704422c2a1e396835a571837aa5ae53285a95"

    /// A `.base.eth` name's address, from Base itself: the registry's
    /// resolver for its node, then that resolver's `addr`. Nil for any other
    /// name, no record, or no answer.
    static func basename(_ name: String) async -> String? {
        let lower = name.lowercased()
        guard lower.hasSuffix(".base.eth") else { return nil }
        let node = ENSName.Universal.namehash(lower)
        func read(_ to: String, _ selector: String) async -> String? {
            guard case .result(let hex) = await WalletApprovals.ethCallKeepingRevert(
                network: "base-mainnet", to: to, data: selector + Keccak256.hexString(node)) else { return nil }
            let digits = hex.lowercased().hasPrefix("0x") ? String(hex.dropFirst(2)) : hex
            guard digits.count == 64, digits.prefix(24).allSatisfy({ $0 == "0" }) else { return nil }
            let address = "0x" + digits.suffix(40)
            return address.dropFirst(2).allSatisfy({ $0 == "0" }) ? nil : address
        }
        // resolver(bytes32) and addr(bytes32).
        guard let resolver = await read(baseRegistry, "0x0178b8bf"),
              let address = await read(resolver, "0x3b3b57de") else { return nil }
        return EIP55.checksum(address)
    }

    /// **A NAME ON ANOTHER NETWORK (ERC-7828, `alice.eth@base`).** The
    /// address the name set for that network, else its default EVM address
    /// (`ENSName.Universal.coinTypes`), never its Ethereum one. A gateway
    /// name is not followed for another network: web3.bio answers one
    /// address for every network, which is the guess this refuses.
    static func resolve(_ raw: String, chainId: Int) async -> String? {
        guard chainId != 1 else { return await resolve(raw) }
        guard !DemoMode.isActive else { return nil }
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard looksLikeName(name) else { return nil }
        for coin in ENSName.Universal.coinTypes(chainId: chainId) {
            guard let data = ENSName.Universal.calldata(for: name, coinType: coin) else { return nil }
            let answer: ENSName.Universal.Answer
            switch await WalletApprovals.ethCallKeepingRevert(network: "eth-mainnet",
                                                              to: ENSName.Universal.address, data: data) {
            case .result(let hex):         answer = ENSName.Universal.answer(coinResult: hex)
            case .reverted(let data):      answer = ENSName.Universal.answer(revertData: data)
            case .unreachable:             answer = .unreadable
            }
            switch answer {
            case .address(let hex): return hex
            case .noAddress: continue
            case .offchain, .unreadable: return nil
            }
        }
        return nil
    }

    /// The primary name an address goes by, when it set one — reverse
    /// resolution through the same resolver (counterparty naming on wallet
    /// transfers, 2026-07-14: "Received 0.2 ETH from vitalik.eth" is a story;
    /// a bare hash is a receipt). Cached per launch INCLUDING misses — a
    /// wallet's counterparties repeat, and a nameless address must not cost
    /// a lookup on every refresh forever. Main-actor because WalletIngest
    /// (the only caller) already is.
    @MainActor private static var reverseCache: [String: String?] = [:]

    @MainActor
    static func reverseName(for hexAddress: String) async -> String? {
        guard !DemoMode.isActive else { return nil }
        let addr = hexAddress.lowercased()
        guard isHexAddress(addr) else { return nil }
        if let cached = reverseCache[addr] { return cached }
        // web3.bio alone (prd §916, §1573): the ENS record whose own address
        // is this one. `names(for:)` already drops the rows web3.bio linked
        // through its graph, so the forward check in `NameResolve` is the
        // only other bar left to clear.
        let name = await Web3Bio.names(for: addr).first(where: { $0.platform == .ens })?.identity
        reverseCache[addr] = name
        return name
    }

    /// The avatar an address (or name) set on its ENS profile — the same
    /// public resolve the counterparty naming uses, reading the `avatar`
    /// field the resolver already returns alongside the name (2026-07-15,
    /// wallet faces). Only a plain http(s) URL is handed back: ENS also
    /// allows `eip155:` NFT-token avatars, which need a token-metadata
    /// gateway to become an image — those fall through to nil so the caller
    /// draws the deterministic identicon instead of a broken image. Cached
    /// per launch INCLUDING misses (a faceless address must not cost a
    /// lookup every foreground). Main-actor because WalletStore, the only
    /// caller, already is.
    @MainActor private static var avatarCache: [String: String?] = [:]

    @MainActor
    static func avatar(for hexOrName: String) async -> String? {
        guard !DemoMode.isActive else { return nil }
        let key = hexOrName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }
        if let cached = avatarCache[key] { return cached }
        let avatar = await Web3Bio.avatar(for: key)
        avatarCache[key] = avatar
        return avatar
    }
}
