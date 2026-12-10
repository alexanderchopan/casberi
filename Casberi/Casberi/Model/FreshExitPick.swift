import Foundation

/// **A PRIVATE EXIT TO A FRESH ADDRESS: THE PURE HALF (improve spec
/// 2026-12-10, ETHBEAT's "exit unlinkability").** Railgun's take-back and
/// Tacit's back-to-public paid the account that shielded, so the deposit
/// and the exit stood on one address. An exit may go instead to a new
/// address of yours, derived from the private root (`FreshAddress.key`) in
/// its own range of indexes, `base` up: far above every receive address
/// (which the watch sweeps back in) and below the Railgun senders.
///
/// - **Never one that was used.** An index this phone booked, an address the
///   book (iCloud) already names, one Ethereum says sent (`nonce > 0`) or
///   holds anything asked about: each is passed over for the next.
/// - **Never one that cannot sign.** The address is the one its key makes,
///   checked when it is picked and again before the exit goes.
/// - **Never a guess.** A fact the node did not answer stops the pick; it
///   never reads as "unused".
/// - **Never quietly back to your account.** Picked and not usable is a
///   refusal, said; the account is only the destination when no new
///   address was asked for.
///
/// Pure, Foundation only: `fresh-exit-selftest.sh`.
enum FreshExitPick {

    /// The first exit index: half the senders' base (`FreshAddress.senderBase`).
    static let base: UInt32 = 0x2000_0000
    /// How many used addresses a pick walks past before it stops.
    static let walkLimit: UInt32 = 20

    /// One exit address this phone booked, before anything was sent to it.
    struct Booked: Codable, Equatable {
        let index: UInt32
        let address: String
        let root: String
        /// "Railgun", "Tacit".
        let place: String
        let at: Date
    }

    /// What was read of a candidate before it is used.
    struct Facts: Equatable {
        let index: UInt32
        /// The address its key makes; nil when the key could not be made.
        let address: String?
        /// The key, made again, signs as `address`.
        let signs: Bool
        /// Ethereum's nonce; nil when not answered.
        let nonce: Int?
        /// Wei and every token asked about, base units; nil when any was not answered.
        let held: [Decimal]?
        /// The book (synced through iCloud) names it.
        let named: Bool
    }

    enum Verdict: Equatable {
        case use(index: UInt32, address: String)
        /// Used before: the next index.
        case skip
        /// Not known: no pick.
        case unknown
    }

    /// The index after the highest this root booked, never under `base`.
    static func nextIndex(_ book: [Booked], root: String) -> UInt32 {
        book.filter { $0.root == root }.map(\.index).max().map { $0 + 1 } ?? base
    }

    static func verdict(_ f: Facts, book: [Booked]) -> Verdict {
        guard f.index >= base, f.index < FreshAddressRange.senderBase else { return .unknown }
        guard let address = f.address, isAddress(address), f.signs else { return .unknown }
        let lower = address.lowercased()
        if f.named || book.contains(where: { $0.address.lowercased() == lower }) {
            return .skip
        }
        guard let nonce = f.nonce, let held = f.held else { return .unknown }
        if nonce > 0 || held.contains(where: { $0 > 0 }) { return .skip }
        return .use(index: f.index, address: address)
    }

    /// The first usable of `walked` (in index order), or why there is none:
    /// an unknown stops the walk, a skip goes on.
    static func first(_ walked: [Facts], book: [Booked]) -> Verdict {
        for f in walked.sorted(by: { $0.index < $1.index }) {
            switch verdict(f, book: book) {
            case .use(let index, let address): return .use(index: index, address: address)
            case .unknown: return .unknown
            case .skip: continue
            }
        }
        return .unknown
    }

    /// Where an exit goes.
    enum Destination: Equatable {
        /// Your account (or co-signer): what it did before.
        case account(String)
        case fresh(index: UInt32, address: String)
        case refuse(Refusal)
    }

    enum Refusal: Equatable { case noAccount, noFresh, notSwitchedOn }

    /// **THE DESTINATION CHOICE.** Off, or not asked for: the account, as
    /// before. Asked for: a usable new address, or a refusal; never the
    /// account in its place.
    static func destination(enabled: Bool, wantsFresh: Bool, account: String?, fresh: Verdict?) -> Destination {
        guard wantsFresh else { return account.flatMap { isAddress($0) ? .account($0) : nil } ?? .refuse(.noAccount) }
        guard enabled else { return .refuse(.notSwitchedOn) }
        if case .use(let index, let address)? = fresh { return .fresh(index: index, address: address) }
        return .refuse(.noFresh)
    }

    /// The exit about to go pays exactly the picked address: checked before
    /// anything is proved or handed.
    static func paysPicked(to: String, picked: String) -> Bool {
        isAddress(to) && to.lowercased() == picked.lowercased()
    }

    static func isAddress(_ s: String) -> Bool {
        s.count == 42 && s.lowercased().hasPrefix("0x") && s.dropFirst(2).allSatisfy(\.isHexDigit)
    }
}

/// The senders' base, restated here so the pure half compiles alone; the
/// self-test holds it equal to `FreshAddress.senderBase`.
enum FreshAddressRange {
    static let senderBase: UInt32 = 0x4000_0000
}
