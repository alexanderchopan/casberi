import Foundation

/// **CHAIN VERIFICATION (Walletbeat Stage 2, "Chain verification").** Your
/// account's Ethereum reads (balance, nonce, code, storage, `eth_call`: the
/// Safe's owners, threshold and nonce) are checked against the beacon chain
/// before they are used, by Helios (a16z's light client, `Vendor/HeliosKit`)
/// running in the app: the beacon chain's sync committee signs each new head,
/// and every answer the node gives is proven against that head's state root.
/// A node that lies is caught; a node that will not prove is not believed.
///
/// Ethereum only (spike 2026-12-06): Base's light client trusts a16z's
/// sequencer-commitment server (down when measured) and the sequencer's own
/// key, and nothing verifies Robinhood (Arbitrum Orbit), so those read as
/// before, from your node or the public ones.
///
/// Pure (Foundation): which reads are checked, the hosts, the checkpoint rule,
/// the beacon node's check and the words. `chain-verify-selftest.sh` holds
/// them; the session is `ChainVerifyStore`'s.
enum ChainVerify {
    /// The one network checked: Ethereum mainnet.
    static let chainId = 1

    /// The reads Helios proves. Anything else (`eth_simulateV1`, receipts,
    /// transactions by hash, fees) reads from the node as before.
    static let methods: Set<String> = [
        "eth_getBalance", "eth_getTransactionCount", "eth_getCode", "eth_getStorageAt", "eth_call",
    ]

    static func verifies(chainId: Int, method: String) -> Bool {
        chainId == Self.chainId && methods.contains(method)
    }

    /// The beacon host when you have none: publicnode's beacon API, over Tor.
    /// It serves the light-client routes over HTTPS (measured). a16z's default
    /// redirects to plain HTTP, Lodestar's ran 119s behind, lightclientdata.org
    /// answered 503: none is used.
    static let publicBeacon = "https://ethereum-beacon-api.publicnode.com"

    /// The node Helios asks for proofs when you have none of your own.
    /// publicnode, since 2026-12-15: it refused a block a few behind the head
    /// on 2026-12-06 and now proves one 64 behind, and its slowest of six
    /// reads took 3.5 s where mevblocker, which holds a request now and then,
    /// took 17 to 20 s.
    static let publicExecution = "https://ethereum-rpc.publicnode.com"
    /// Asked as well when the first is slow or fails. Its answer is proven
    /// against the same block. Never beside a node of your own: your reads
    /// are then that node's alone.
    static let publicExecutionSecond = "https://rpc.mevblocker.io"

    static func execution(own: String?) -> String { own ?? publicExecution }
    static func executionSecond(own: String?) -> String? { own == nil ? publicExecutionSecond : nil }
    static func beacon(own: String?) -> String { own ?? publicBeacon }

    /// **WHERE TO START IS NEVER ONE HOST'S WORD (2026-12-15).** publicnode
    /// serves both the beacon chain and the proofs, so its first checkpoint,
    /// the one answer nothing proves, is asked of two others: Sigma Prime
    /// (who make Lighthouse) and Attestant, both running ethPandaOps'
    /// Checkpointz. Not asked when the beacon node is yours.
    static let checkpointWitnesses = ["https://mainnet.checkpoint.sigp.io",
                                      "https://mainnet-checkpoint-sync.attestant.io"]

    /// Where your beacon node is kept, beside your nodes (`OwnNode.Settings`):
    /// never a chain id, and never counted as a network.
    static let beaconKey = -1

    // MARK: - The checkpoint

    /// A finalized beacon block root Helios starts from, and when it was
    /// learned. Helios refuses one older than 14 days (weak subjectivity); a
    /// day short of that is the app's limit, so a session never starts on
    /// one about to be refused.
    struct Checkpoint: Codable, Equatable, Sendable {
        var root: String
        var at: Date
    }

    static let checkpointLife: TimeInterval = 13 * 86_400

    /// The kept checkpoint, if it can still start a session.
    static func usable(_ kept: Checkpoint?, now: Date) -> Checkpoint? {
        guard let kept, isRoot(kept.root) else { return nil }
        let age = now.timeIntervalSince(kept.at)
        return age >= 0 && age < checkpointLife ? kept : nil
    }

    /// A block root: `0x` and 64 hex digits, not all zero.
    static func isRoot(_ text: String) -> Bool {
        let t = text.lowercased()
        guard t.hasPrefix("0x"), t.count == 66 else { return false }
        let digits = t.dropFirst(2)
        return digits.allSatisfy(\.isHexDigit) && digits.contains { $0 != "0" }
    }

    /// The root in a beacon node's `/eth/v1/beacon/headers/finalized` answer.
    static func finalizedRoot(_ json: Any?) -> String? {
        guard let data = (json as? [String: Any])?["data"] as? [String: Any],
              let root = data["root"] as? String, isRoot(root) else { return nil }
        return root.lowercased()
    }

    /// The slot beside that root, which a witness is asked about.
    static func finalizedSlot(_ json: Any?) -> Int? {
        guard let data = (json as? [String: Any])?["data"] as? [String: Any],
              let header = (data["header"] as? [String: Any])?["message"] as? [String: Any],
              let slot = Int(header["slot"] as? String ?? ""), slot > 0 else { return nil }
        return slot
    }

    /// A witness's `/eth/v1/beacon/blocks/<slot>/root` answer: Checkpointz
    /// leaves the `0x` off.
    static func witnessRoot(_ json: Any?) -> String? {
        guard let data = (json as? [String: Any])?["data"] as? [String: Any],
              let said = (data["root"] as? String)?.lowercased() else { return nil }
        let root = said.hasPrefix("0x") ? said : "0x" + said
        return isRoot(root) ? root : nil
    }

    /// Whether `root` may start a session: one witness at least says the same,
    /// and none says another. A witness that did not answer is nil.
    static func agreed(_ root: String, witnesses: [String?]) -> Bool {
        let said = witnesses.compactMap { $0 }
        return !said.isEmpty && said.allSatisfy { $0 == root }
    }

    // MARK: - The session

    /// How long a first sync may take before the read goes to the node
    /// unchecked: 1.1–1.3s measured from a fresh checkpoint on the simulator,
    /// plus Tor.
    static let syncWait = 20
    /// A session with no read for this long is stopped: while it runs it
    /// fetches every new block whole (~71 KB gzipped every 12s, measured).
    static let idleStop: TimeInterval = 90
    /// How often Move, open on Ethereum, asks for the newest block, so the
    /// session outlives `idleStop` while you type.
    static let keepWarmEvery: TimeInterval = 45
    /// After a failure, reads go to the node unchecked for this long rather
    /// than each waiting out another `syncWait`.
    static let coolOff: TimeInterval = 120

    /// **A READ WAITS THIS LONG FOR ITS PROOF, THEN THE NODE ANSWERS (user,
    /// 2026-12-15: a swap sat on Checking for 58 seconds, then "couldn't
    /// reach Ethereum").** Only the first sync was bounded: a proof over a
    /// slow circuit (~34 s measured on the phone, 2026-12-10) held each read
    /// for as long as it took, and a swap makes several in a row. It is then
    /// a read that could not be proven, as after any failure, and the Nodes
    /// page says so.
    static let readWait: TimeInterval = 8
    /// After one ran out, reads go straight to the node for this long, or
    /// until a proof comes back within `syncWait`.
    static let slowFor: TimeInterval = 60

    static func isSlow(since: Date?, now: Date) -> Bool {
        guard let since else { return false }
        let age = now.timeIntervalSince(since)
        return age >= 0 && age < slowFor
    }

    /// Whether a read should ask Helios now, given the last failure.
    static func shouldTry(lastFailure: Date?, now: Date) -> Bool {
        guard let lastFailure else { return true }
        return now.timeIntervalSince(lastFailure) >= coolOff || now < lastFailure
    }

    /// Helios's answer (the JSON a node gives: `"0x…"`) as `rpc` returns it.
    static func value(_ json: String) -> Any? {
        guard let data = json.data(using: .utf8),
              let v = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed),
              !(v is NSNull) else { return nil }
        return v
    }

    // MARK: - Your beacon node

    /// Mainnet's genesis validators root: a beacon node answering with any
    /// other is another chain's, and never used.
    static let mainnetGenesisRoot = "0x4b363db94e286120d76eb905340fdd4e54bfe9f06bf33ff6cf5ad27f511bfe95"

    /// What a beacon node said to the two questions: its genesis (`/eth/v1/beacon/genesis`)
    /// and the light client's finality update, whose attested slot says it
    /// serves the routes Helios needs.
    static func beaconVerdict(genesis: Any?, update: Any?) -> OwnNode.Verdict {
        guard let g = (genesis as? [String: Any])?["data"] as? [String: Any],
              let root = (g["genesis_validators_root"] as? String)?.lowercased() else { return .noAnswer }
        guard root == mainnetGenesisRoot else { return .wrongChain(0) }
        guard let data = (update as? [String: Any])?["data"] as? [String: Any],
              let header = (data["attested_header"] as? [String: Any])?["beacon"] as? [String: Any],
              let slot = Int(header["slot"] as? String ?? "") else { return .noAnswer }
        return .answers(chainId: chainId, block: slot)
    }

    /// The beacon block's words: "Ethereum · slot 13,201,664", or the refusal.
    static func beaconWords(_ v: OwnNode.Verdict) -> (text: String, ok: Bool) {
        switch v {
        case .answers:
            return (String(localized: "Connected"), true)
        case .wrongChain:
            return (String(localized: "Not Ethereum's beacon chain"), false)
        case .noAnswer:
            return (String(localized: "Did not answer as a beacon node"), false)
        case .notAnAddress:
            return (String(localized: "Not an address"), false)
        }
    }

    // MARK: - What the page says

    enum State: Equatable, Sendable {
        /// Not part of this build (the Mac), or not asked yet.
        case idle
        case checking
        /// The last read was proven against this block.
        case verified(block: Int)
        /// The last read could not be proven; it was read from the node as
        /// before, and this says why.
        case notVerified(String)
    }

    static var title: String { String(localized: "Checked against Ethereum") }
    static var beaconTitle: String { String(localized: "Beacon chain") }
    static var beaconPrompt: String { String(localized: "Address") }

    /// The line under Ethereum's block, and whether it is the green one.
    static func words(_ s: State) -> (label: String, text: String, ok: Bool)? {
        switch s {
        case .idle: return nil
        case .checking: return (title, String(localized: "Checking"), true)
        case .verified(let block):
            return (title, String(localized: "Block \(block.formatted(.number.grouping(.automatic)))"), true)
        case .notVerified(let why):
            return (String(localized: "Not verified"), why, false)
        }
    }

    /// The call itself was refused (a revert), proven like any answer: the
    /// node is asked and refuses it the same way, and nothing failed.
    static func isRefusal(_ raw: String) -> Bool {
        raw.lowercased().contains("revert")
    }

    /// **A DISPROOF IS NOT AN OUTAGE (owner, 2026-12-23: "do 10").** The
    /// node answered and its proof did not hold against the beacon chain, or
    /// it answers for another chain: that answer is refused, never read from
    /// the node unproven as a host that is down is. Helios's own words for
    /// it, and no wider: "proof" alone would catch a node that only failed
    /// to send one.
    static func isDisproof(_ raw: String) -> Bool {
        let t = raw.lowercased()
        return ["invalid account proof", "invalid storage proof", "code hash mismatch",
                "root mismatch", "incorrect network"].contains { t.contains($0) }
    }

    /// How long a disproof stands: the reads after it are refused too, since
    /// the node asked next is the one that lied.
    static func disproved(at: Date?, now: Date) -> Bool {
        guard let at else { return false }
        return now >= at && now.timeIntervalSince(at) < coolOff
    }

    static let tookTooLong = "took too long"

    /// A failure's reason, in a few words: Helios's own text is a chain of
    /// Rust errors, never shown whole.
    static func reason(_ raw: String) -> String {
        let t = raw.lowercased()
        if t == tookTooLong { return String(localized: "The beacon chain did not answer in time") }
        if t.contains("did not sync") || t.contains("out of sync") { return String(localized: "The beacon chain did not answer in time") }
        if t.contains("checkpoint") { return String(localized: "The checkpoint was refused") }
        if t.contains("proof") || t.contains("invalid") || t.contains("mismatch") { return String(localized: "The node's answer did not prove") }
        if t.contains("tor") { return String(localized: "Tor did not connect") }
        return String(localized: "The node or beacon chain did not answer")
    }
}
