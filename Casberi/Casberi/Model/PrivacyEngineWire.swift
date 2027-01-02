import Foundation

/// WHAT CROSSES BETWEEN THE APP AND THE PRIVACY POOLS ENGINE.
///
/// The engine is 0xBow's open TypeScript SDK in a hidden web view
/// (`PrivacyEngine`). Swift calls one function, `casberiEngine.call(method,
/// paramsJSON)`, and always gets one JSON envelope back:
/// `{"ok":true,"value":…}` or `{"ok":false,"error":{"name":…,"message":…}}`.
/// Big numbers travel as 0x-hex strings. What comes back is public — a
/// transaction to sign, a commitment, an amount, a timing — while the keys,
/// note secrets and proofs stay inside the page (`handle` names one).
///
/// Pure (Foundation only): `privacy-engine-selftest.sh` compiles it.
enum PrivacyEngineWire {

    enum Method: String, CaseIterable {
        case info, open, close, isRegistered, prepareRegister, prepareDeposit
        case discover, check, prepareTransfer, prepareWithdraw, bench, labelHash, relay
        case prepareRagequit, prepareYieldDeposit, prepareBridgedYieldDeposit
        case verifyHoldings, release
        case quoteSwap, prepareSwap
        case yieldEarned, points
    }

    struct Failure: Error, Equatable, Decodable {
        let name: String
        let message: String
    }

    struct Empty: Codable, Equatable {}

    private struct Envelope<Value: Decodable>: Decodable {
        let ok: Bool
        let value: Value?
        let error: Failure?
    }

    /// Decodes an envelope into `Value`, or throws the engine's `Failure`.
    /// A reply that is not an envelope is a failure too, never a value.
    static func decode<Value: Decodable>(_ type: Value.Type, from json: String) throws -> Value {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(Envelope<Value>.self, from: data) else {
            throw Failure(name: "BadReply", message: String(json.prefix(200)))
        }
        if envelope.ok, let value = envelope.value { return value }
        throw envelope.error ?? Failure(name: "BadReply", message: "ok without a value")
    }

    static func encode<Params: Encodable>(_ params: Params) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(params), as: UTF8.self)
    }

    // MARK: - Requests

    struct Open: Encodable {
        /// 32 bytes, 0x-hex: the software key (`PrivacyPoolsKey`).
        let seed: String
        let revocableKeyIndex: String
        /// The address that owns the keystore entry: your account.
        let owner: String
        let network: PrivacyNetwork
    }

    /// The check against Ethereum: no open account, only the
    /// network and the commitments `discover` returned.
    struct Check: Encodable {
        let network: PrivacyNetwork
        let notes: [CheckNote]
    }

    /// A note as its leaf is made: the vault inserts
    /// Poseidon(tag, commitment, the block's timestamp), not the commitment.
    struct CheckNote: Encodable, Equatable {
        let commitment: String
        let createdAtBlock: String?
    }

    /// One wallet's Ethereum holdings to read through the verified provider:
    /// nil is the network's own coin.
    struct VerifyHoldings: Encodable, Equatable {
        let chainId: Int
        let rpcUrl: String
        let owner: String
        let tokens: [String?]
    }

    struct Deposit: Encodable, Equatable {
        let tokenId: String
        let value: String
    }

    struct Spend: Encodable, Equatable {
        let tokenId: String
        let amount: String
        let recipient: String
        /// Max: the engine sends up to `amount`, as much as the notes hold
        /// once the fee is quoted (2026-11-26). Nil is left out of the JSON.
        var upTo: Bool? = nil
        /// Max's fallback: the largest note alone, one per send.
        var oneNote: Bool? = nil
    }

    /// A swap inside the pool (2026-12-14): `from` and `to` are tokens, the
    /// amount 0x-hex base units of `from`, the relayer's fee inside it.
    /// `atLeast` is the least of `to` the person was shown: under it the
    /// engine stops, with nothing sent.
    struct Swap: Encodable, Equatable {
        let from: String
        let to: String
        let amount: String
        var upTo: Bool? = nil
        var atLeast: String? = nil
    }

    /// Into a yield pool: the most of the token the deposit may
    /// spend, 0x-hex base units, fees included.
    struct YieldDeposit: Encodable, Equatable {
        let tokenId: String
        let budget: String
    }

    struct Label: Encodable, Equatable {
        /// 0x-hex, as `PreparedDeposit.label` carries it.
        let label: String
    }

    /// One note to take back, by its commitment.
    struct Ragequit: Encodable, Equatable {
        let commitment: String
    }

    struct Bench: Encodable, Equatable {
        let circuit: String
        let singleThread: Bool
    }

    // MARK: - Replies

    struct Info: Decodable, Equatable {
        let sdk: String
        let snarkjs: String
        let secureContext: Bool
        let webAssembly: Bool
        let workers: Bool
        let cores: Int
    }

    struct Opened: Decodable, Equatable {
        let viewingPublicKey: String
        let keysMs: Int
        let sessionMs: Int
    }

    struct Registered: Decodable, Equatable {
        let registered: Bool
        let ms: Int
    }

    struct Tx: Codable, Equatable {
        let to: String
        let data: String
        let value: String
    }

    struct Registration: Decodable, Equatable {
        let alreadyRegistered: Bool
        let txs: [Tx]
        let ms: Int
    }

    struct Proof: Decodable, Equatable {
        let circuit: String?
        let ms: Int
    }

    struct PreparedDeposit: Decodable, Equatable {
        let handle: String
        let tx: Tx
        let approvals: [Tx]
        let commitment: String
        let label: String
        /// Poseidon(label), decimal: what 0xBow's ASP files the deposit
        /// under. The raw label reads `unknown` forever.
        let labelHash: String
        let ms: Int
        let proofs: [Proof]
    }

    /// A yield deposit, proved: the router's call (for ETH its
    /// value is `maxUnderlyingIn`, the router refunding what it did not use),
    /// a token's approvals, the note, and the sizing — shares bought, the
    /// token they cost now, the most it may cost. Hex base units.
    struct PreparedYieldDeposit: Decodable, Equatable {
        let handle: String
        let tx: Tx
        let approvals: [Tx]
        let commitment: String
        let label: String
        let labelHash: String
        let share: String
        let shares: String
        let underlyingNeeded: String
        let maxUnderlyingIn: String
        let ms: Int
        let proofs: [Proof]
    }

    /// A yield deposit a bridge's handler pays on Ethereum: the
    /// router's call alone, no approvals, sized with the bridge's headroom.
    struct PreparedBridgedDeposit: Decodable, Equatable {
        let tx: Tx
        let commitment: String
        let label: String
        let labelHash: String
        let share: String
        let shares: String
        let ms: Int
        let proofs: [Proof]
    }

    struct LabelHash: Decodable, Equatable {
        let labelHash: String
    }

    struct Note: Decodable, Equatable {
        let commitment: String
        let tokenId: String
        let value: String
        let status: String
        let label: String
        /// The time the vault stamped into the note's leaf; nil when unknown.
        var createdAtBlock: String? = nil
    }

    struct Balance: Decodable, Equatable {
        let tokenId: String
        let value: String
    }

    struct Discovered: Decodable, Equatable {
        let notes: [Note]
        let balances: [Balance]
        let ms: Int
    }

    /// The time `points` prices the stretch since the last epoch up to.
    struct PointsAsk: Encodable, Equatable {
        let nowSeconds: Int
    }

    /// Privacy Pools points on the open account, 0xBow's own figure
    /// (`PoolPoints`): "ok" with the total and its day's growth in
    /// points-wei (18 decimals, decimal strings) and the early-rate
    /// multiplier in basis points, or "unavailable" with why.
    struct Points: Decodable, Equatable {
        struct Rate: Decodable, Equatable {
            let min: Int
            let max: Int
        }
        let status: String
        var total: String? = nil
        var perDay: String? = nil
        var earlyRate: Rate? = nil
        var unknown: Int? = nil
        var reason: String? = nil
    }

    /// What each yield share has earned, as 0xBow's SDK computed it for the
    /// open account (`PrivateEarned`): "ok" with the figure and its bound,
    /// or "unavailable" with why.
    struct Earned: Decodable, Equatable {
        struct Pool: Decodable, Equatable {
            let share: String
            let status: String
            var earned: String? = nil
            var bound: String? = nil
            var reason: String? = nil
        }
        let pools: [Pool]
        let ms: Int
    }

    /// The balance `discover` found, checked against Ethereum itself through
    /// Kohaku's verified provider: each tree's root proven known
    /// to its contract, and every note counted a leaf of the proven state tree.
    struct Checked: Decodable, Equatable {
        struct Tree: Decodable, Equatable {
            let leaves: Int
            /// The root rebuilt from the node's logs equals the contract's
            /// current root at `atBlock`, proven.
            let known: Bool
            /// The block the logs were read to, where the root was proven.
            var atBlock: Int? = nil
            /// Read again from the first block after a first read differed.
            var rescanned: Bool? = nil
            let readMs: Int
            let verifyMs: Int
        }
        let checked: Bool
        let trees: [String: Tree]
        let notes: Int
        let notesMissing: Int
        /// Counted notes whose time is unknown, so not checked.
        var notesUnplaced: Int? = nil
        let ms: Int
    }

    /// What the verified provider read, token by token: an amount in whole
    /// tokens (`formatUnits`), or why it could not be proven.
    struct VerifiedHoldings: Decodable, Equatable {
        struct Token: Decodable, Equatable {
            let contract: String?
            let amount: String?
            let error: String?
        }
        let tokens: [Token]
        let ms: Int
    }

    struct PreparedSpend: Decodable, Equatable {
        let handle: String
        let ms: Int
        let proofs: [Proof]
        /// The relayer's signed quote, as far as the app reads it: on a yield
        /// pool the fee is shares, and what the router pays the
        /// recipient is `quotedUnderlyingOut`, never less than the floor.
        var fee: SpendFee? = nil
    }

    /// What a swap would leave you with now, hex base units of each token;
    /// the fee alone is in shares of the token sold.
    struct SwapQuote: Decodable, Equatable {
        let shares: String
        let feeShares: String
        /// What reaches the exchange: the amount less the relayer's fee.
        let sold: String
        /// What the new private note is worth.
        let gets: String
        /// What LI.FI expected the whole of `sold` to buy.
        let marketGets: String
        let ms: Int
    }

    /// A swap, its deposit proved and the relayer's terms signed: the note it
    /// makes, kept once the relayer takes it.
    struct PreparedSwap: Decodable, Equatable {
        let handle: String
        let sold: String
        let gets: String
        let commitment: String
        let label: String
        let labelHash: String
        let share: String
        let noteShares: String
        let ms: Int
    }

    struct SpendFee: Decodable, Equatable {
        var feeAmount: String? = nil
        var amountSent: String? = nil
        var quotedUnderlyingOut: String? = nil
        var minUnderlyingOut: String? = nil
    }

    /// A prepared spend, named for the relayer.
    struct Handle: Codable, Equatable {
        let handle: String
    }

    /// What the relayer posted: the transaction's hash.
    struct Relayed: Decodable, Equatable {
        let tx: String
        let ms: Int
    }

    /// A relayed transaction, by its hash (`release`).
    struct RelayedTx: Codable, Equatable {
        let tx: String
    }

    /// How many notes a reverted relay gave back.
    struct Released: Decodable, Equatable {
        let released: Int
    }

    /// Whether the viewing key the keystore answered with is `mine`, the open
    /// account's. Nil for no answer, or no key registered.
    static func registered(_ answer: String?, is mine: String) -> Bool? {
        guard let answer = answer?.lowercased(), answer.hasPrefix("0x"), answer.count == 66,
              answer.dropFirst(2).contains(where: { $0 != "0" }) else { return nil }
        return answer == mine.lowercased()
    }

    /// Which of the private roots on this phone (oldest first) holds the pool's
    /// account on Ethereum: the one whose keys the keystore was seen to hold,
    /// while it is still here, else the oldest. A root made on a new phone may
    /// be the one that registered, and an older one arrive after it.
    static func account(roots: [String], registered: String?) -> String? {
        registered.flatMap { roots.contains($0) ? $0 : nil } ?? roots.first
    }

    /// **WHAT ETHEREUM DID WITH A RELAYED SEND (0xBow, website-v2 #125).**
    /// An `eth_getTransactionReceipt` answer: true it went, false it was
    /// mined and reverted (nothing spent), nil not mined yet or unreadable.
    static func relayOutcome(receipt: Any?) -> Bool? {
        guard let r = receipt as? [String: Any], let status = (r["status"] as? String)?.lowercased() else { return nil }
        switch status {
        case "0x1": return true
        case "0x0": return false
        default: return nil
        }
    }

    /// A ragequit, proved: the transaction for the account's
    /// owner to sign, the whole note's value and where the circuit sends it.
    struct PreparedRagequit: Decodable, Equatable {
        let handle: String
        let tx: Tx
        let value: String
        let recipient: String
        let ms: Int
        let proofs: [Proof]
    }

    struct Benched: Decodable, Equatable {
        let circuit: String
        let loadMs: Int
        let witnessMs: Int
        let proveMs: Int
        let verifies: Bool
        let wasmBytes: Int
        let zkeyBytes: Int
    }

    // MARK: - Where a node request goes

    /// The JSON-RPC methods a request body names: one object or a batch.
    static func rpcMethods(_ body: String?) -> [String] {
        guard let data = body?.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) else { return [] }
        let calls = (json as? [[String: Any]]) ?? ((json as? [String: Any]).map { [$0] } ?? [])
        return calls.compactMap { $0["method"] as? String }
    }

    /// The URL a request to the network's node is sent to: one asking for
    /// logs goes to the node that keeps the whole history (`logsUrl`), and
    /// everything else, or any request to another host, where it was going.
    static func routed(_ url: URL, body: String?, rpcUrl: String, logsUrl: String) -> URL {
        guard let node = URL(string: rpcUrl), url.host?.lowercased() == node.host?.lowercased(),
              rpcMethods(body).contains("eth_getLogs"), let logs = URL(string: logsUrl) else { return url }
        return logs
    }

    /// How long a log window is waited on before another circuit asks it. A
    /// read of the pool is some ninety windows, each answered in 2 s, and MEV
    /// Blocker takes one request in six and never answers it: at 60 s a
    /// circuit, a send stood on "Preparing…" for a quarter of an hour. Left
    /// soon the first time, and given longer each time after, for a slow Tor.
    static func logWait(unanswered: Int) -> TimeInterval { [8, 20, 40][min(max(unanswered, 0), 2)] }
    static func readsLogs(_ body: String?) -> Bool { rpcMethods(body).contains("eth_getLogs") }

    /// Whether a request nobody answered is asked again: the relayer's and a
    /// log window, twice more. One window lost fails the whole read.
    static func asksAgain(unanswered: Int, relayer: Bool, body: String?) -> Bool {
        unanswered < 3 && (relayer || readsLogs(body))
    }

    /// The history node lags the head by a block, and answers a range that
    /// reaches past it with an error: that request goes back to the node.
    static func missesHead(_ body: String) -> Bool {
        body.range(of: "beyond current head", options: .caseInsensitive) != nil
    }

    /// A free node's "slow down", by status or in the body: retried after a
    /// pause, never handed to the SDK as an answer.
    /// MEV Blocker's busy answer to a log window (`-32603 service temporarily
    /// unavailable`, Ethereum) is the same kind: asked again, it
    /// answers.
    static func throttled(status: Int, body: String) -> Bool {
        status == 429 || body.range(of: #"too many requests|rate.?limit|temporarily unavailable"#,
                                    options: [.regularExpression, .caseInsensitive]) != nil
    }

    // MARK: - The network door

    /// Whether the engine may reach `url`: https, no credentials in the URL,
    /// the default port, and a host the engine's own `NetworkReach` entries
    /// declare (`declared`), on the label boundary. Everything else the page
    /// asks for is refused before it leaves the phone.
    /// What a request from the page is for. The page names it;
    /// the app files the request under that service and checks it against
    /// that service's hosts. Only the Wallet's holdings check has one.
    enum Purpose: String {
        case holdings
    }

    /// The circuit a request asks for: one wallet's address, or nothing.
    /// Anything that is not a plain EVM address is ignored, so the page can
    /// never pick a circuit by another name.
    static func isolation(_ raw: Any?, naming request: String) -> String? {
        guard let text = raw as? String,
              text.range(of: #"^0x[0-9a-fA-F]{40}$"#, options: .regularExpression) != nil else { return nil }
        let address = text.lowercased()
        // Named in the URL or body as given, or as an ABI word (no 0x,
        // 24 zero-padded).
        let haystack = request.lowercased()
        guard haystack.contains(address) || haystack.contains(String(address.dropFirst(2))) else { return nil }
        return address
    }

    static func allows(_ url: URL, declared: [String]) -> Bool {
        guard url.scheme == "https", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443,
              let host = url.host?.lowercased(), !host.isEmpty else { return false }
        return declared.contains { declaredHost in
            let d = declaredHost.lowercased()
            return host == d || host.hasSuffix("." + d)
        }
    }
}

/// **THE KILL SWITCH.** Private money on Ethereum — your
/// private balance, earning on Aave — is ON in every build, the App Store's
/// and TestFlight's included (user, 2026-10-26: "we want it on for app store
/// and testflight"). This one constant turns it off in a hurry: false, and no
/// screen offers it, the engine refuses Ethereum (`PrivacyNetwork.check`) and
/// nothing reads its pool. Sepolia and the DEBUG test sender stay DEBUG-only.
enum PrivateMainnet {
    static let on = true
}

/// One Privacy Pools v2 deployment the engine may use: Sepolia (the DEBUG
/// build's test money) and Ethereum. `check` refuses every other
/// chain, and Ethereum when the kill switch is off.
struct PrivacyNetwork: Codable, Equatable {
    let chainId: Int
    let rpcUrl: String
    let aspUrl: String
    let relayerUrl: String
    /// The relayer's signer: on chain it posts transfers itself, so a
    /// transfer's proof names it as the processor.
    let relayerAddress: String
    let transferProcessor: String
    /// PrivacyPoolRelay: the caller of a relayed withdrawal.
    let withdrawProcessor: String
    let entrypoint: String
    let pool: String
    let keystore: String
    let aspRegistry: String
    let fromBlock: Int
    /// 0xBow's yield pools here: what is private earns on Aave.
    /// Empty on Sepolia, which has none.
    var yield: [YieldPool] = []
    /// 0xBow's contract that swaps one private balance for another
    /// (2026-12-14). The one exchange it allows is LI.FI. Nil where none is.
    var relaySwaps: String? = nil
    /// Where a swap's price and route come from.
    static let swapHost = "https://li.quest"

    /// One yield pool: the share token the pool holds (ppETH, ppUSDC), the
    /// token you hold (WETH, USDC), the router that wraps on the way in and
    /// unwraps on the way out (ppETH's takes and pays native ETH), and the
    /// zap that turns loose shares back into the token (after Take it back).
    struct YieldPool: Codable, Equatable {
        /// What the app calls the money: "ETH" for ppETH, "USDC" for ppUSDC.
        let symbol: String
        let native: Bool
        let share: String
        let shareDecimals: Int
        let underlying: String
        let underlyingDecimals: Int
        let router: String
        let zap: String
    }

    var name: String { chainId == 1 ? "Ethereum" : "Sepolia" }
    var isTest: Bool { Self.testnets.contains(chainId) }

    /// Sepolia's v2 deployment (V9, pool 4), as 0xBow's dev ASP lists it
    /// (`/global/public/entrypoints`), its staging relayer answers
    /// (`/v1/details/evm/11155111`) and the SDK's `DEPLOYMENTS` pins,
    /// read 2026-10-26. The relayer is the v2 staging one; the website's
    /// source writes it as `relayer-staging.example`.
    static let sepolia = PrivacyNetwork(
        chainId: 11_155_111,
        rpcUrl: "https://ethereum-sepolia-rpc.publicnode.com",
        aspUrl: "https://api-dev.0xbow.io",
        relayerUrl: "https://relayer-v2-staging-149184580131.us-east1.run.app",
        relayerAddress: "0x4Ba5fF376865b370790A56276C63e7984DCFf1f7",
        transferProcessor: "0x4Ba5fF376865b370790A56276C63e7984DCFf1f7",
        withdrawProcessor: "0x7430cc030d7eb8C83E76cD983996982C8C054204",
        entrypoint: "0xEB3e3961008952348445513e418ad6F43C23ca9a",
        pool: "0x09b94d3127019298757A6ceeB7911922085f7C01",
        keystore: "0x6d264aCb9C3A7A3105c29470AfE2F5F1EC203C73",
        aspRegistry: "0x35D29EFDCf067599ab4A53cf40229477f0b1cA9c",
        // The KEYSTORE's first block, not pool 4's (10,994,884): the SDK
        // takes one `deploymentBlock` for every contract, and the keystore
        // is older; scanning from the pool leaves holes in its tree and a
        // spend's witness fails (`keystoreLeaves.0 undefined`).
        fromBlock: 10_932_354)

    /// **ETHEREUM**, 0xBow's production v2 (pool 1), read
    /// 2026-10-26 from the production relayer (`/v1/details/evm/1`: the
    /// contracts, the signer, the processors and the yield pools), the ASP
    /// (`api-v2.0xbow.io/global/public/entrypoints`: the keystore) and the
    /// chain (`PoolVault.keystore()`, `.aspRegistry()`, each address's code;
    /// the implementations are verified on Sourcify).
    /// `tools/privacy-pools-engine/mainnet-sim.mjs` runs every move against
    /// these addresses in simulation.
    /// Its node: yours where you gave one for Ethereum, which then reads
    /// every call and log, as every other read of your account does
    /// (`YourAccountChain.rpc`); else MEV Blocker. `-moneyForks` (DEBUG,
    /// simulator) is this Mac's private copy, as `YourAccountOp.ethereum`'s
    /// is (scripts/money-forks.sh).
    static let publicEthereumNode = "https://rpc.mevblocker.io"
    static var ethereumNode: String {
        #if DEBUG && targetEnvironment(simulator)
        if UserDefaults.standard.bool(forKey: "moneyForks") { return "http://127.0.0.1:8545" }
        #endif
        return OwnNodeStore.nodes(for: 1, else: [publicEthereumNode])[0]
    }
    /// Built on every read, so a node you set or cleared takes the next
    /// engine open.
    static var ethereum: PrivacyNetwork { PrivacyNetwork(
        chainId: 1,
        // State, calls and logs through Tor from MEV Blocker: the
        // SDK reads logs in 10,000-block windows, which MEV Blocker answers
        // through Tor, now and then after a "temporarily unavailable" the
        // door waits out (measured 2026-10-26: the v2 contracts' 2,912 logs
        // since the keystore's first block, every window answered).
        // PublicNode walls old logs behind a token, Tenderly refuses Tor,
        // and Flashbots answers pruned windows with NOTHING (235 of 2,912).
        rpcUrl: ethereumNode,
        aspUrl: "https://api-v2.0xbow.io",
        relayerUrl: "https://relayer-v2-prod-149184580131.us-east1.run.app",
        relayerAddress: "0x9e2f1B234953F46c6091636290E9035618EA3C07",
        transferProcessor: "0x9e2f1B234953F46c6091636290E9035618EA3C07",
        withdrawProcessor: "0x01a8Fa4dbb60187aD8d3c3d08E7Fb8C14198A461",
        entrypoint: "0xca1e072236D231130059eeA6Bfceb7F4e9a1F0C3",
        pool: "0x0Eb42804BF897662aF851370eaeAdcDBEC1b97ed",
        keystore: "0x6E463391c79b7e1A88eF26E0B023f9A6C9938a71",
        aspRegistry: "0x259C0BEa1d783c202509BD3b2688d23b8AEf58B0",
        // The keystore's first log, 25,884,231: older than the PoolVault
        // (25,884,277) and the Entrypoint (25,884,284), and far older than
        // the ASP's own `fromBlock` (25,893,288), which would leave holes.
        fromBlock: 25_884_231,
        yield: [
            YieldPool(symbol: "ETH", native: true,
                      share: "0x66051920D25af4E3596A8a46309F4D045F9D83B7", shareDecimals: 18,
                      underlying: "0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2", underlyingDecimals: 18,
                      router: "0x77613D670BB9fD48A9898D0eac8ebf21B566F960",
                      zap: "0x33c1eEf370bBb447414156CFc4fDABD434776EAf"),
            YieldPool(symbol: "USDC", native: false,
                      share: "0xC246aFb23482fF9596E9cee5f1f678eFe0EB1ad6", shareDecimals: 18,
                      underlying: "0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48", underlyingDecimals: 6,
                      router: "0xe76E793d776c1e207aD7a7fa7C57d27420d85110",
                      zap: "0x9Ea986BcDF6784D85B518b15bEEE1E65b585817B"),
            // ppUSDT (2026-12-06), from 0xBow's relayer details: after USDC,
            // so every `first { !$0.native }` still means USDC. USDT's
            // approve-to-zero is the SDK's (`planApprovals`).
            YieldPool(symbol: "USDT", native: false,
                      share: "0xA4cF419558Ef36CC6FfB666195684dC963910426", shareDecimals: 18,
                      underlying: "0xdAC17F958D2ee523a2206206994597C13D831ec7", underlyingDecimals: 6,
                      router: "0x13a0b86bac3e0C29bd64fED7BCD2EE84f371f41C",
                      zap: "0xDC3D922df81FC7B7f58229431ED91acB0482f3A5"),
        ],
        // From the production relayer's details, read 2026-12-14.
        relaySwaps: "0xd0395c08DD8eA7671a7A65bDca8E473e8E8260a8") }

    /// The node old logs come from: PublicNode answers "pruned
    /// history unavailable" for the keystore's first blocks, and every other
    /// free Sepolia node tried caps the range or rate-limits; Tenderly's
    /// gateway served the whole range (measured 2026-10-26). It lags the
    /// head by a block, so a request it answers "beyond current head" goes
    /// back to `rpcUrl` (`SepoliaLogs`). Ethereum reads its logs from its
    /// own node (`logsUrl` nil there).
    static let sepoliaLogsUrl = "https://sepolia.gateway.tenderly.co"

    var logsUrl: String? { chainId == Self.sepolia.chainId ? Self.sepoliaLogsUrl : nil }

    /// **THE STANDBY NODE (2026-12-02, as 0xBow's own app does since 1.8.0,
    /// #139).** When MEV Blocker does not answer, or answers with a server
    /// error, an ordinary call (a balance, a contract read, gas) goes once to
    /// PublicNode. NEVER a log read: PublicNode walls old logs behind a token,
    /// and a node answering a log window wrongly makes notes vanish
    /// (`standbyTakes`). Sepolia has none, and neither does a network read
    /// from your own node: a standby would send your reads where you said not to.
    var standbyRpcUrl: String? {
        guard chainId == 1, OwnNodeStore.settings.address(for: chainId) == nil else { return nil }
        return "https://ethereum.publicnode.com"
    }

    /// Whether the standby may answer this request: no `eth_getLogs` in it,
    /// and no transaction sent (those stay on MEV Blocker, which keeps them
    /// from being front-run).
    static func standbyTakes(_ body: String?) -> Bool {
        let methods = PrivacyEngineWire.rpcMethods(body)
        return !methods.isEmpty && !methods.contains("eth_getLogs") && !methods.contains("eth_sendRawTransaction")
    }

    static let testnets: Set<Int> = [11_155_111]

    /// The networks the engine may open: Sepolia, and Ethereum unless the
    /// kill switch is off.
    static var served: Set<Int> { PrivateMainnet.on ? testnets.union([1]) : testnets }

    /// The network private money uses in this build: Ethereum; in a DEBUG
    /// build Sepolia, unless `-privateNetwork ethereum` asks for Ethereum
    /// (the simulator's test notes live on Sepolia). Nil: none (the kill
    /// switch is off).
    static func current(debugAsks: String?) -> PrivacyNetwork? {
        #if DEBUG
        if debugAsks == "ethereum" { return PrivateMainnet.on ? .ethereum : nil }
        return .sepolia
        #else
        return PrivateMainnet.on ? .ethereum : nil
        #endif
    }

    /// The network a note was made on, if this build serves it.
    static func forChain(_ chainId: Int) -> PrivacyNetwork? {
        switch chainId {
        case sepolia.chainId: .sepolia
        case ethereum.chainId: PrivateMainnet.on ? .ethereum : nil
        default: nil
        }
    }

    /// The yield pool serving `token`: its share, its underlying, or ETH for
    /// the pool whose router takes native ETH.
    func yieldPool(for token: String) -> YieldPool? {
        let t = token.lowercased()
        return yield.first { $0.share.lowercased() == t || $0.underlying.lowercased() == t
            || ($0.native && t == "0xeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee") }
    }

    /// The dollar pools, USDC first: every yield pool but ETH's.
    var dollars: [YieldPool] { yield.filter { !$0.native } }

    /// The dollar pool for `symbol` ("USDC", "USDT"), nil for ETH.
    func dollar(_ symbol: String) -> YieldPool? { dollars.first { $0.symbol == symbol } }

    enum Refusal: Error, Equatable { case notServed(Int), noPins(Int) }

    /// The gate every `open` passes first.
    func check() throws {
        guard Self.served.contains(chainId) else { throw Refusal.notServed(chainId) }
        guard PrivacyArtifacts.pins(chainId: chainId) != nil else { throw Refusal.noPins(chainId) }
    }

    /// The hosts this network's engine reaches, for the door above.
    var hosts: [String] {
        ([rpcUrl, aspUrl, relayerUrl] + (logsUrl.map { [$0] } ?? []) + (standbyRpcUrl.map { [$0] } ?? [])
            + (relaySwaps == nil ? [] : [Self.swapHost]))
            .compactMap { URL(string: $0)?.host?.lowercased() }
    }
}
