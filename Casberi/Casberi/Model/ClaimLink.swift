import Foundation

/// **CLAIM LINKS: PAY ANYONE WITH A LINK, PRIVATELY
/// (docs/specs/claim-links-spec.md, decided 2026-12-11).** Your private ETH
/// goes to a new one-time address whose key is only in a link; the person
/// you give it to opens the link on casberi.app, says where it goes, and the
/// page signs one transfer there. No app, no sign-up, no address up front.
///
/// - **The link:** `https://casberi.app/claim#v1.<eth|base>.<key>`. The key
///   rides the fragment, which a browser never sends to a server.
/// - **The key is derived** (`PrivateRoot.Purpose.claimLinks`, a counter per
///   link) from the private root in iCloud Keychain, so a new phone walks the
///   same keys back and an unclaimed link can always be taken back.
/// - **A link is settled by its key's first transaction:** the key's nonce
///   leaving 0 means someone with the link (or this phone, taking it back)
///   has moved it. A balance of 0 does not say so: a claim leaves the gas
///   it did not use behind.
///
/// Foundation only: `scripts/claim-links-selftest.sh` compiles this file whole.
enum ClaimLink {

    /// Where the page lives.
    static let page = "https://casberi.app/claim"
    static let version = "v1"

    /// The networks a link may be on, Ethereum first (the owner, 2026-12-11:
    /// "we want to always look for ways to make it easier for people to use
    /// ethereum b/c it is the world computer").
    static let networks: [(chainId: Int, word: String, name: String)] = [
        (1, "eth", "Ethereum"),
        (8453, "base", "Base"),
    ]

    static func name(_ chainId: Int) -> String? { networks.first { $0.chainId == chainId }?.name }

    /// The smallest link: $5, so fees are never most of it.
    static let leastUSD: Double = 5

    /// After a week unclaimed, the link's row says so (decision 4).
    static let nudgeAfter: TimeInterval = 7 * 24 * 60 * 60

    /// A link made and never seen funded is let go after two days: its send
    /// did not go (the relayer refused, the sheet was closed before it ran).
    static let unfundedAfter: TimeInterval = 2 * 24 * 60 * 60

    // MARK: - The link

    /// The link for `key` (32 bytes) on `chainId`; nil for another network
    /// or a key that is not 32 bytes.
    static func url(chainId: Int, key: [UInt8]) -> String? {
        guard key.count == 32, let word = networks.first(where: { $0.chainId == chainId })?.word else { return nil }
        return page + "#" + version + "." + word + "." + key.map { String(format: "%02x", $0) }.joined()
    }

    /// A link's network and key; nil for anything that is not exactly one.
    static func parse(_ link: String) -> (chainId: Int, key: [UInt8])? {
        guard let hash = link.firstIndex(of: "#"), String(link[..<hash]) == page else { return nil }
        let parts = link[link.index(after: hash)...].split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0] == version,
              let chainId = networks.first(where: { $0.word == parts[1] })?.chainId,
              parts[2].count == 64, parts[2].allSatisfy({ $0.isHexDigit && !$0.isUppercase }) else { return nil }
        var key: [UInt8] = []
        var i = parts[2].startIndex
        while i < parts[2].endIndex {
            let j = parts[2].index(i, offsetBy: 2)
            guard let b = UInt8(parts[2][i..<j], radix: 16) else { return nil }
            key.append(b)
            i = j
        }
        return (chainId, key)
    }

    // MARK: - What a link is

    enum State: String, Codable, Equatable {
        /// Booked for a send that has not been seen to land.
        case made
        /// Funded, nobody has moved it.
        case waiting
        /// Moved by someone with the link.
        case claimed
        /// Moved home by this phone.
        case back
    }

    struct Link: Codable, Equatable, Identifiable {
        /// The counter its key was derived at.
        let index: UInt32
        /// Where it was paid (Ethereum until Send picks Base).
        var chainId: Int
        /// The key's address, checksummed.
        let address: String
        /// The private root it was derived from (`PrivateRootKey.currentID`).
        let root: String
        let made: Date
        var state: State = .made
        /// Wei the link was last read holding while it waited.
        var held: String?
        /// When it was settled (claimed or taken back), as first seen.
        var settled: Date?
        /// This phone's take-back, once sent.
        var backTx: String?
        /// When Send started paying it; nil while booked and never sent.
        var sent: Date?

        var id: String { address.lowercased() }
    }

    /// What one read of the link's address says it is now. `nonce` and
    /// `balance` are decimal; a link this phone took back stays `.back`.
    static func next(_ link: Link, nonce: String, balance: String, now: Date) -> State {
        if link.state == .back || link.state == .claimed { return link.state }
        if nonce != "0" { return link.backTx == nil ? .claimed : .back }
        if balance != "0" { return .waiting }
        return link.state
    }

    /// Whether a link is still worth reading: waiting, or made recently
    /// enough that its send may yet land.
    static func reads(_ link: Link, now: Date) -> Bool {
        switch link.state {
        case .waiting: true
        case .made: link.sent.map { now.timeIntervalSince($0) < unfundedAfter } ?? false
        case .claimed, .back: false
        }
    }

    /// Whether the row says it has waited a week.
    static func nudges(_ link: Link, now: Date) -> Bool {
        link.state == .waiting && now.timeIntervalSince(link.sent ?? link.made) >= nudgeAfter
    }

    // MARK: - Moving it

    /// The gas a link's transfer may use: estimated each time and held to
    /// it. A plain transfer to an address is 21,000; to a smart account
    /// (yours is a Safe), its `receive` runs too.
    static let transferGasCap = 100_000

    /// What a transfer of the whole link sends: the balance less the gas at
    /// `maxFee` and Base's fee for the transaction's bytes on Ethereum
    /// (`l1Fee`, 0 on Ethereum). Nil when that leaves nothing. Wei, decimal.
    static func sendable(balance: String, gas: Int, maxFee: String, l1Fee: String = "0") -> String? {
        guard let have = Decimal(string: balance), let fee = Decimal(string: maxFee), let l1 = Decimal(string: l1Fee),
              gas > 0, gas <= transferGasCap else { return nil }
        let left = have - Decimal(gas) * fee - l1
        guard left > 0 else { return nil }
        var whole = left, rounded = Decimal()
        NSDecimalRound(&rounded, &whole, 0, .down)
        return rounded > 0 ? NSDecimalNumber(decimal: rounded).stringValue : nil
    }

    /// Base's GasPriceOracle (an OP Stack predeploy) and its
    /// `getL1FeeUpperBound(uint256)`: the most the L1 part of a transaction
    /// of that many unsigned bytes may cost.
    static let gasOracle = "0x420000000000000000000000000000000000000f"
    static let l1FeeUpperBound = "0xf1c7a58b"
    /// An EIP-1559 transfer is about 120 bytes unsigned; 200 gives room.
    static let transferBytes = 200

    /// The oracle call's data for `transferBytes`.
    static var l1FeeCall: String {
        l1FeeUpperBound + String(repeating: "0", count: 64 - String(transferBytes, radix: 16).count) + String(transferBytes, radix: 16)
    }
}
