import Foundation
import LocalAuthentication

/// **YOUR ACCOUNT ON CHAIN: the reads, and the one send.** Public
/// nodes for the reads, public ERC-4337 bundlers for the send, all keyless and
/// tried in order (`YourAccountOp.Network`), every request through
/// `IngestSupport`'s one transport so the ledger sees its host. Nothing here
/// carries more than the account's own public address and the operation it
/// signed.
///
/// A send (`send(_:)`): which key the account answers to on that network is
/// read from Safe's shared signer, never remembered; the next key is made;
/// the bundler estimates (with a balance override, so a short balance says
/// so in words rather than as an AA21); the module hashes; the Enclave signs
/// behind Face ID; the passkey factory checks the exact bytes; the bundler
/// takes it; the receipt says whether it landed and the shared signer
/// whether the key moved.
enum YourAccountChain {
    typealias Network = YourAccountOp.Network

    struct Failure: Error, Equatable {
        let message: String
        /// Whose words these are, when they are not the app's: Move draws the
        /// service's mark in place of its name (user: "if we say
        /// relay we should show their logo. and not say 'said'").
        var from: String? = nil
        /// Refused for good: the simulation says it would fail, so asking
        /// another key instead (the spend limit's fallback) would not help.
        var settled = false
        /// The one step to take after "Nothing was sent" (best-wallet spec
        /// F): set where the cause is known to pass, a node or bundler that
        /// did not answer. A message that names its own step leaves it nil.
        var next: String? = nil
        /// Thrown after the operation was handed to a bundler (improve spec
        /// 2026-12-10, item 3): whether anything moved cannot be known
        /// from here, so Move says "may have gone through", never "Nothing
        /// was sent".
        var afterSending = false
        /// The bundler's own text, before `worded`: what kind of refusal it
        /// is can be read only there. Nil when none answered.
        var raw: String? = nil
        /// A bundler asked before this answer said nothing, and may hold it.
        var silent = false
        init(message: String, from: String? = nil, settled: Bool = false, next: String? = nil, afterSending: Bool = false) {
            self.message = message; self.from = from; self.settled = settled; self.next = next
            self.afterSending = afterSending
        }
        /// A node or bundler that did not answer: worth one more try.
        static func noAnswer(_ message: String) -> Failure {
            Failure(message: message, next: String(localized: "Try again in a minute"))
        }
    }

    private static let service = "Your account"

    // MARK: - JSON-RPC

    private static func post(_ url: String, _ method: String, _ params: [Any],
                             as caller: String = service, wait: TimeInterval? = nil) async -> (result: Any?, error: String?, refused: Bool) {
        let body: [String: Any] = ["jsonrpc": "2.0", "id": 1, "method": method, "params": params]
        // One circuit per account (security review 2026-12-18): an operation
        // is isolated by its `sender`, never by whichever address the body's
        // key order put first (the paymaster, the factory).
        let sender = ((params.first as? [String: Any])?["sender"] as? String)?.lowercased()
        let (json, status) = await IngestSupport.$torIsolation.withValue(IngestSupport.torIsolation ?? sender) {
            await IngestSupport.$torWait.withValue(wait) {
                await IngestSupport.postJSONBody(url, body: body, service: caller)
            }
        }
        guard let root = json as? [String: Any] else { return (nil, status == 0 ? nil : "HTTP \(status)", false) }
        if let error = root["error"] as? [String: Any] {
            let said = (error["message"] as? String) ?? "\(error)"
            return (nil, status == 429 && !PublicPendingRule.isBusy(said) ? "HTTP 429: \(said)" : said, true)
        }
        return (root["result"], nil, false)
    }

    /// A node's answer: the first host that answers wins; a refusal (an
    /// `error` object) is the answer too, since the next host would refuse it
    /// the same way.
    /// **A FIGURE FOR THE TOTAL, NOT A FACT A MOVE IS BUILT ON (2026-12-10).**
    /// Measured on the phone: Helios took ~34 s to answer Earn's lent read,
    /// so the total ran out its 5 s bound on every launch and stood on the
    /// last reading. Set only around `LendMove.readLent`, the total's read:
    /// it goes to the node over Tor, as every other part of the total does
    /// (Zerion and Alchemy are not proven either). The whole read that
    /// follows, which Earn's page and every move use, is still proven.
    @TaskLocal static var quickRead = false

    static func rpc(_ net: Network, _ method: String, _ params: [Any], verify: Bool = true) async throws -> Any {
        // CHAIN VERIFICATION (`ChainVerify`): Ethereum's balance, nonce,
        // code, storage and calls are proven against the beacon chain by
        // Helios, which asks the same node (yours, or the public one) for the
        // proofs. One it could not prove reads from the node below, and the
        // Nodes page says "Not verified". `verify: false` is for the reads an
        // operation is built from (its nonce, whether the account exists):
        // Helios answers at its verified head, a block or so behind, which
        // could build the next send on the last one's nonce, and the
        // EntryPoint checks both itself, so a lie there fails, never spends.
        if verify, !Self.quickRead, !YourAccountOp.pretending, ChainVerify.verifies(chainId: net.chainId, method: method),
           Self.verifiesSubject(params), let verified = await ChainVerifyStore.read(method, params) {
            // A disproved answer is refused, never read unproven below.
            if verified is ChainVerifyStore.Disproved {
                throw Failure(message: String(localized: "The node's answer did not prove"))
            }
            return verified
        }
        // YOUR OWN NODE: that network's reads go to it and to
        // nothing else, directly — falling back to the list would send your
        // address where you said not to.
        if let own = OwnNodeStore.settings.address(for: net.chainId) {
            let (result, error, _) = await post(own, method, params, as: OwnNodeStore.service)
            if let result, !(result is NSNull) { return result }
            if let error, PublicPendingRule.isBusy(error) { throw Failure.noAnswer(String(localized: "Your node for \(net.name) is busy")) }
            throw error.map { Failure(message: $0) } ?? .noAnswer(String(localized: "Your node for \(net.name) did not answer"))
        }
        // A node's read is small: 20s over Tor, then a fresh circuit. The
        // bundler keeps the long wait, since pricing an operation is not.
        return try await firstNode(net, method, params)
    }

    /// How long a node has before the next is asked beside it: a read is
    /// 1–3s over Tor, and a stalled one held 40s before the second node
    /// was tried at all (user, 2026-12-15).
    static let nextNodeAfter: TimeInterval = 6

    /// The first of `net`'s nodes to answer. The next one joins as soon as
    /// one fails, or after `nextNodeAfter` with no word. When the last one is
    /// busy the list is asked once more: on Ethereum the first node stalls on
    /// about one call in ten and answers the same call at once when asked
    /// again, so a busy second node ended a swap one more ask would have made.
    private static func firstNode(_ net: Network, _ method: String, _ params: [Any]) async throws -> Any {
        struct Asked: @unchecked Sendable { let params: [Any] }
        struct Said: @unchecked Sendable { let result: Any?; let error: String?; let refused: Bool }
        let asked = Asked(params: params)
        return try await withThrowingTaskGroup(of: Said?.self) { group in
            defer { group.cancelAll() }
            var last: String?
            var next = 0, waiting = 0, again = false
            func ask(after pause: TimeInterval = 0) {
                guard next < net.rpcs.count else { return }
                let url = net.rpcs[next]
                next += 1
                waiting += 1
                group.addTask {
                    if pause > 0 { try? await Task.sleep(for: .seconds(pause)) }
                    let (result, error, refused) = await post(url, method, asked.params, wait: 20)
                    return Said(result: result, error: error, refused: refused)
                }
                guard next < net.rpcs.count else { return }
                group.addTask { try? await Task.sleep(for: .seconds(nextNodeAfter)); return nil }
            }
            ask()
            while waiting > 0, let word = try await group.next() {
                guard let said = word else { ask(); continue }
                waiting -= 1
                if let result = said.result, !(result is NSNull) { return Said(result: result, error: nil, refused: false) }
                if let error = said.error { last = error }
                // **A BUSY NODE IS NOT A REFUSAL.** A call the node
                // itself refused (a revert) would be refused by the next the same
                // way; a 429 is the node's load, not the call: `mainnet.base.org`
                // answered 20 of 60 balance reads in a burst over one circuit
                // with a 429, and every one the next node was never asked.
                // A 429 can come as an `error` object too, so the words are
                // read, not only whether there was one.
                let busy = said.error.map(PublicPendingRule.isBusy) ?? false
                if said.refused, !busy, method == "eth_call" { break }
                if busy, !again, next >= net.rpcs.count {
                    again = true
                    next = 0
                    ask(after: 1)
                } else {
                    ask()
                }
            }
            throw nodeFailure(last, on: net)
        }.result!
    }

    /// The time on Ethereum's latest block, which is what the 48-hour waits
    /// count by; nil when no node answered. Always the app's own list, on a
    /// circuit of its own: it names no address, and a wait that guards the
    /// account cannot take its time from a node set on the phone.
    static func latestBlockTime() async -> Date? {
        await IngestSupport.$torIsolation.withValue("clock") {
            TransferTimes.time(fromBlockResult: try? await firstNode(YourAccountOp.ethereum, "eth_getBlockByNumber", ["latest", false]))
        }
    }

    /// What a read no public node answered says: a node's load or outage in
    /// the app's words, with the step that passes it; a refusal of the call
    /// itself in the node's, which callers read.
    static func nodeFailure(_ error: String?, on net: Network) -> Failure {
        guard let error, !error.hasPrefix("HTTP ") || PublicPendingRule.isBusy(error) else {
            return .noAnswer(String(localized: "\(net.name) did not answer"))
        }
        return PublicPendingRule.isBusy(error) ? .noAnswer(PublicPendingRule.busy(network: net.name)) : Failure(message: error)
    }

    /// A network's bundlers in the order asked: its own list, then on
    /// Robinhood Alchemy's (2026-12-09), whose address carries the Wallet's
    /// shared read key and so is built here, not in `YourAccountOp`.
    static func bundlers(_ net: Network) -> [String] {
        net.chainId == YourAccountOp.robinhood.chainId
            ? net.bundlers + ["https://robinhood-mainnet.g.alchemy.com/v2/\(IngestSupport.alchemyKey)"]
            : net.bundlers
    }

    /// The first bundler that answers. A refusal of the operation itself
    /// (an AA code, a signature) is the answer, never an outage to route past.
    static func bundler(_ net: Network, _ method: String, _ params: [Any]) async throws -> Any {
        var last = "No bundler answered on \(net.name)"
        // **ONLY PRICING TAKES LONG.** A send, a receipt or a gas
        // price is as small as a node's read: 20s over Tor, then the next
        // circuit, never the minute (twice) every bundler call waited.
        //
        // **PRICING, TOO, WITHIN A BOUND (2026-12-18).** The estimate waited
        // a minute a circuit, twice, at Pimlico and then at Candide: four
        // minutes on "Checking" before anything was said. It waits 25 s now;
        // Pimlico is still asked first, the fallback joining only once
        // Pimlico has failed or 8 s have passed without its answer.
        if method == "eth_estimateUserOperationGas" {
            return try await estimate(net, method, params)
        }
        let wait: TimeInterval = 20
        var raw: String?, silent = false
        for url in bundlers(net) {
            let (result, error, _) = await post(url, method, params, wait: wait)
            // How often a public bundler turns a send away, kept on the phone.
            BundlerTally.record(url: url, method: method, answered: result != nil && !(result is NSNull), error: error)
            if let result, !(result is NSNull) { return result }
            if let error {
                last = worded(error, on: net)
                raw = error
                NSLog("bundler| %@ %@ → %@", URL(string: url)?.host ?? url, method, error)
                if BundlerTally.isOperations(error) { break }
            } else {
                silent = true
            }
        }
        var failure = Failure(message: last)
        failure.raw = raw
        failure.silent = silent
        throw failure
    }

    /// The estimate, Pimlico first (owner, 2026-12-05: "i want to keep using
    /// pimlico"): each bundler after it joins when every one before it has
    /// failed, or `hedge` seconds after the one before it began. The first
    /// answer wins; a refusal of the operation itself (an AA code) is one.
    private static func estimate(_ net: Network, _ method: String, _ params: [Any]) async throws -> Any {
        final class Race: @unchecked Sendable {
            private let lock = NSLock()
            private var done = false, left: Int, failed = 0
            private var last: String
            private let c: CheckedContinuation<Result<Any, Failure>, Never>
            init(_ n: Int, last: String, _ c: CheckedContinuation<Result<Any, Failure>, Never>) { left = n; self.last = last; self.c = c }
            func answer(_ r: Result<Any, Failure>?, said: String?) {
                lock.lock(); defer { lock.unlock() }
                guard !done else { return }
                left -= 1
                if r == nil { failed += 1 }
                if let said { last = said }
                if let r { done = true; c.resume(returning: r); return }
                if left == 0 { done = true; c.resume(returning: .failure(Failure(message: last))) }
            }
            /// Whether bundler `i` may be asked: the race is open and every
            /// one before it has failed.
            func turn(_ i: Int) -> Bool? {
                lock.lock(); defer { lock.unlock() }
                if done { return nil }
                return failed >= i
            }
        }
        let hedge: TimeInterval = 8
        let urls = bundlers(net)
        let none = String(localized: "No bundler answered on \(net.name)")
        guard !urls.isEmpty else { throw Failure(message: none) }
        let outcome = await withCheckedContinuation { (c: CheckedContinuation<Result<Any, Failure>, Never>) in
            let race = Race(urls.count, last: none, c)
            for (i, url) in urls.enumerated() {
                Task {
                    let start = Date().addingTimeInterval(hedge * Double(i))
                    while Date() < start {
                        guard let mine = race.turn(i) else { race.answer(nil, said: nil); return }
                        if mine { break }
                        try? await Task.sleep(for: .milliseconds(250))
                    }
                    guard race.turn(i) != nil else { race.answer(nil, said: nil); return }
                    let (result, error, _) = await post(url, method, params, wait: 25)
                    BundlerTally.record(url: url, method: method, answered: result != nil && !(result is NSNull), error: error)
                    if let result, !(result is NSNull) { race.answer(.success(result), said: nil); return }
                    guard let error else { race.answer(nil, said: nil); return }
                    NSLog("bundler| %@ %@ → %@", URL(string: url)?.host ?? url, method, error)
                    let said = worded(error, on: net)
                    race.answer(BundlerTally.isOperations(error) ? .failure(Failure(message: said)) : nil, said: said)
                }
            }
        }
        return try outcome.get()
    }

    /// Pimlico's own methods (`pimlico_*`, `pm_*`), asked of
    /// Pimlico alone: no other bundler on the list knows them, and its
    /// "method not found" must never stand in for Pimlico's own refusal.
    static func pimlico(_ net: Network, _ method: String, _ params: [Any]) async throws -> Any {
        guard let url = net.bundlers.first(where: { URL(string: $0)?.host?.hasSuffix("pimlico.io") == true }) else {
            throw Failure.noAnswer(String(localized: "No bundler answered on \(net.name)"))
        }
        let (result, error, _) = await post(url, method, params, wait: 20)
        if let result, !(result is NSNull) { return result }
        NSLog("bundler| pimlico %@ → %@", method, error ?? "no answer")
        throw error.map { Failure(message: worded($0, on: net)) } ?? .noAnswer(String(localized: "No bundler answered on \(net.name)"))
    }

    /// **WHAT TO ADD, NOT THAT SOMETHING IS SHORT (user, on "Needs … ETH,
    /// with the fee": "we should be able to tell the user that").** The ETH
    /// to add, rounded up so adding it is enough; an account not yet on the
    /// network says why its first send costs more.
    static func shortOfETH(need: String, held: String, on net: Network, deployed: Bool) -> String {
        let add = roundedUp(YourAccountOp.difference(need, held))
        return deployed
            ? String(localized: "Add \(add) ETH on \(net.name) for the fee")
            : String(localized: "Add \(add) ETH on \(net.name): your first send sets up the account")
    }

    /// Wei as ETH, rounded UP to two significant figures: 0.000719… is
    /// "0.00072", so adding what is said is enough.
    static func roundedUp(_ wei: String) -> String {
        guard let w = Double(wei), w > 0 else { return "0" }
        let eth = w / 1e18
        let scale = pow(10, 1 - floor(log10(eth)))
        let up = (eth * scale).rounded(.up) / scale
        return up.formatted(.number.precision(.significantDigits(1...2)).locale(Locale(identifier: "en_US_POSIX")))
    }

    /// A bundler's refusal in the app's words: the ones
    /// a person can meet are said as what happened; the rest keep the
    /// bundler's, which name an AA code the logs can be read by.
    static func worded(_ error: String, on net: Network) -> String {
        PublicPendingRule.worded(error, network: net.name)
    }

    static func ethCall(_ net: Network, to: String, data: [UInt8], verify: Bool = true) async throws -> String {
        guard let hex = try await rpc(net, "eth_call", [["to": to, "data": SafeABI.hex(data)], "latest"],
                                      verify: verify) as? String
        else { throw Failure.noAnswer("\(net.name) gave no answer") }
        return hex
    }

    // MARK: - Reads

    /// What the account holds of `token` on `net`, in base units; nil when no
    /// node answered.
    static func balance(_ net: Network, _ token: YourAccountOp.Token, of account: String) async -> String? {
        if let contract = token.contract {
            let data = YourAccount.sel("balanceOf(address)") + YourAccount.w(account)
            // The account's circuit, never the token's (spec 2026-12-10 item 8).
            guard let hex = await IngestSupport.$torIsolation.withValue(account.lowercased(), operation: {
                try? await ethCall(net, to: contract, data: data)
            }) else { return nil }
            return YourAccountOp.decimal(hexQuantity: hex.count > 2 ? hex : "0x0")
        }
        guard let hex = try? await rpc(net, "eth_getBalance", [account, "latest"]) as? String else { return nil }
        return YourAccountOp.decimal(hexQuantity: hex)
    }

    /// **THE FEE ALREADY PAID IN (user's first swap on Ethereum, measured:
    /// 0.00221 ETH stayed behind).** The EntryPoint takes the most a fee can
    /// be before an operation runs and keeps what was not spent as the
    /// account's deposit, which pays the next fee first; so what can pay is
    /// the balance AND the deposit. "0" when no node answered.
    static func feeDeposit(_ net: Network, of account: String) async -> String {
        let data = YourAccount.sel("balanceOf(address)") + YourAccount.w(account)
        guard let hex = try? await ethCall(net, to: YourAccount.entryPoint, data: data), hex.count > 2 else { return "0" }
        return YourAccountOp.decimal(hexQuantity: hex) ?? "0"
    }

    /// Whether the account is on `net`, for a check that must not pass on an
    /// answer nobody gave: no code is said only when a node says "0x".
    static func hasCode(_ net: Network, _ account: String) async throws -> Bool {
        guard let code = try await rpc(net, "eth_getCode", [account, "latest"]) as? String, code.hasPrefix("0x") else {
            throw Failure.noAnswer(String(localized: "\(net.name) did not answer"))
        }
        return code.count > 2
    }

    static func isDeployed(_ net: Network, _ account: String) async throws -> Bool {
        let code = try await rpc(net, "eth_getCode", [account, "latest"], verify: false) as? String ?? "0x"
        return code.count > 2
    }

    /// A contract, as opposed to an address someone holds a key to. An
    /// EIP-7702 delegation (`0xef0100` ‖ the delegate, 23 bytes: MetaMask's
    /// and Coinbase's smart-account upgrade of an ordinary wallet) is still a
    /// key-held wallet — its key signs, and Safe takes that signature (measured on the user's own wallet).
    static func isContract(_ net: Network, _ address: String) async throws -> Bool {
        let code = (try await rpc(net, "eth_getCode", [address, "latest"]) as? String ?? "0x").lowercased()
        return YourAccountOp.isContractCode(code)
    }

    /// The sequence under nonce `key` (24 bytes; empty is key 0).
    static func nonce(_ net: Network, _ account: String, key: [UInt8] = []) async throws -> UInt64 {
        let keyWord = key.count == 24 ? [UInt8](repeating: 0, count: 8) + key : YourAccount.w(0)
        let data = YourAccount.sel("getNonce(address,uint192)") + YourAccount.w(account) + keyWord
        let word = try await ethCall(net, to: YourAccount.entryPoint, data: data, verify: false)
        return UInt64(word.suffix(16), radix: 16) ?? 0
    }

    /// The x of the key Safe's shared signer holds for the account on `net`:
    /// the chain's own word on which key signs now. nil when it holds none
    /// (the account is not on this network yet, so key 0 signs its creation).
    static func configuredX(_ net: Network, _ account: String) async throws -> [UInt8]? {
        let data = YourAccount.sel("getConfiguration(address)") + YourAccount.w(account)
        let answer = try await ethCall(net, to: YourAccount.sharedSigner, data: data)
        guard let bytes = SafeABI.hexBytes(answer), bytes.count >= 32 else { return nil }
        let x = Array(bytes.prefix(32))
        return x.allSatisfy { $0 == 0 } ? nil : x
    }

    // MARK: - The send

    /// Where a send stands, for the page to say.
    /// `cosigning`: Face ID has passed and the Signer's wallet is asked
    /// (the foot said "Confirm with Face ID" for all of it).
    enum Stage: Equatable { case preparing, signing, cosigning, sending, landing }

    struct Sent: Equatable {
        enum Outcome: Equatable {
            /// On chain and it worked. `transaction` is nil when the nonce
            /// moved but no bundler would say which transaction carried it.
            case landed(transaction: String?, rotated: Bool)
            /// Taken, and not seen on chain within two minutes. NOT a
            /// failure: the page says so and clears the send, so it cannot be
            /// paid twice by a second tap.
            case pending
            case dryRun
        }
        let outcome: Outcome
        let network: Network
    }

    /// Who signs an operation: this phone's Enclave key through Safe's shared
    /// signer, or the recovery key through its own passkey signer.
    struct Signer {
        let owner: String
        let x: [UInt8]
        let y: [UInt8]
        let sign: (_ digest: [UInt8], _ reason: String) async throws -> (r: [UInt8], s: [UInt8])
    }

    /// The account's Signer: an address of the person's
    /// own, an owner of the Safe, asked for `r ‖ s ‖ v` over the SafeOp hash
    /// when an operation needs both keys.
    struct CoSigner {
        let owner: String
        /// `typedData` is the SafeOp as `eth_signTypedData_v4` takes it,
        /// whose digest is `hash`.
        let sign: (_ hash: [UInt8], _ typedData: String) async throws -> [UInt8]
    }

    /// The device key the chain says signs for the account on `net` — the
    /// account must exist there, or key 0 signs its creation (only on the
    /// phone that made it).
    static func deviceSigner(_ net: Network, _ account: String, deployed: Bool) async throws -> (index: Int, signer: Signer) {
        let index: Int
        if deployed {
            guard let x = try await configuredX(net, account), let i = YourAccountKey.index(matchingX: x) else {
                throw Failure(message: String(localized: "This iPhone's keys no longer sign for your account on \(net.name)"))
            }
            // The chain answers to a key this phone made but can no longer
            // use (Face ID re-enrolled, a restore without its keys).
            guard YourAccountKey.holds(i) else {
                throw Failure(message: String(localized: "This device's \(net.name) key stopped working. Re-add in Security"))
            }
            index = i
        } else {
            guard YourAccountKey.holdsOrigin else {
                throw Failure(message: String(localized: "Only the iPhone that made your account can add it to \(net.name)"))
            }
            index = 0
        }
        guard let key = YourAccountKey.publicKey(index) else {
            throw Failure(message: String(localized: "This send could not be written"))
        }
        return (index, Signer(owner: YourAccount.sharedSigner, x: key.x, y: key.y) { digest, reason in
            try await YourAccountKey.sign(digest, with: index, reason: reason)
        })
    }

    /// Prepare, sign behind Face ID, send and follow it until the chain says
    /// whether it landed. Every payment must be on one network: one operation
    /// is one chain. A thrown `Failure` means NOTHING was paid — or, for
    /// "failed on chain", only the fee — never "it might have".
    ///
    /// `dryRun` (DEBUG's `-yourAccountProbe`) does everything up to the
    /// bundler's `eth_sendUserOperation` — the estimate, both hashes, the
    /// Enclave's signature and the passkey factory's check of it — then
    /// stops: nothing is sent, and a short balance is reported, not refused.
    static func send(_ payments: [YourAccountOp.Payment], reason: String, dryRun: Bool = false, coSigner: CoSigner? = nil,
                     report: @escaping @Sendable (String) -> Void = { _ in },
                     stage: @escaping @Sendable (Stage) async -> Void) async throws -> Sent {
        try await transact(payments.map(Item.send), reason: reason, dryRun: dryRun, coSigner: coSigner, report: report, stage: stage).sent
    }

    // MARK: - Recovery

    /// Where the recovery key stands for the account on one network.
    enum RecoveryState: Equatable {
        /// The account does not exist on this network yet.
        case notThere
        case missing
        case added
    }

    /// The recovery key's Safe passkey signer — the same address on every
    /// network, derived on the phone from the factory's CREATE2
    /// (`SafeWebAuthn.signerAddress`). Never read from a node: that answer
    /// becomes a threshold-1 owner (security review 2026-12-18).
    static func recoverySigner(x: [UInt8], y: [UInt8]) async throws -> String {
        guard let signer = SafeWebAuthn.signerAddress(x: x, y: y) else {
            throw Failure(message: String(localized: "The recovery key has no signer"))
        }
        return signer
    }

    static func owners(_ net: Network, _ account: String) async throws -> [String] {
        let answer = try await ethCall(net, to: account, data: YourAccount.sel("getOwners()"))
        return SafeCall.decodeAddressArray(answer) ?? []
    }

    /// The one account a real install may run on before the adapter path is
    /// proven: a throwaway named by address in DEBUG (`-adapterThrowaway
    /// <0x…>`), never in a build anyone else runs.
    private static func throwaway(_ account: String) -> Bool {
        #if DEBUG
        guard let named = UserDefaults.standard.string(forKey: "adapterThrowaway") else { return false }
        return WalletWatch.sameAddress(named, account)
        #else
        return false
        #endif
    }

    /// Safe's fallback-handler slot, `keccak256("fallback_manager.handler.address")`.
    private static let fallbackHandlerSlot = "0x6c9a6c4a39284e37ed1cf53d337577d14212a4870fb976a4366c693b939918d5"

    /// The contract the account answers through on `net`: the 7579 adapter
    /// once it is the fallback handler, else the module.
    static func accountEntry(_ net: Network, _ account: String) async throws -> YourAccountOp.Entry {
        guard let word = try await rpc(net, "eth_getStorageAt", [account, fallbackHandlerSlot, "latest"]) as? String,
              let bytes = SafeABI.hexBytes(word), bytes.count == 32 else {
            throw Failure.noAnswer(String(localized: "\(net.name) did not answer"))
        }
        let handler = "0x" + Keccak256.hexString(Array(bytes.suffix(20)))
        return WalletWatch.sameAddress(handler, YourAccount7579.adapter) ? .adapter : .module4337
    }

    /// The Safe's threshold: how many owners a transaction needs.
    static func threshold(_ net: Network, _ account: String) async throws -> Int {
        let answer = try await ethCall(net, to: account, data: YourAccount.sel("getThreshold()"))
        guard let n = SafeCall.decodeUInt(answer) else {
            throw Failure.noAnswer(String(localized: "\(net.name) did not answer"))
        }
        return n
    }

    /// The account onto Safe's 7579 adapter: one
    /// operation, signed by this phone. SIMULATION ONLY until the adapter's
    /// send path is built and proven — after a real install every send must
    /// speak the adapter's encoding, and today's would be refused.
    static func installAdapter(on net: Network, reason: String, dryRun: Bool,
                               report: @escaping @Sendable (String) -> Void = { _ in },
                               stage: @escaping @Sendable (Stage) async -> Void) async throws -> Sent {
        guard let account = YourAccountKey.address else {
            throw Failure(message: String(localized: "There is no account on this iPhone"))
        }
        await stage(.preparing)
        // Not there yet: the account is created by this same operation, on
        // the phone that made it, as a first send creates it.
        let deployed = try await isDeployed(net, account)
        if deployed {
            guard try await accountEntry(net, account) == .module4337 else {
                throw Failure(message: String(localized: "Your account is already on it"))
            }
        }
        let (signerIndex, device) = try await deviceSigner(net, account, deployed: deployed)
        let next = try YourAccountKey.nextKey(after: signerIndex)
        guard let nextKey = YourAccountKey.publicKey(next) else {
            throw Failure(message: String(localized: "This send could not be written"))
        }
        let outcome = try await operate(net, account: account, deployed: deployed,
                                        calls: YourAccount7579.installCalls(account: account),
                                        rotateTo: nextKey, payments: [], signer: device, reason: reason,
                                        dryRun: dryRun, report: report, stage: stage)
        return Sent(outcome: await settle(outcome, net, account, next: next, x: nextKey.x), network: net)
    }

    // MARK: - A session left standing (retired)

    /// Every session the account has on Smart Sessions.
    static func sessionIds(_ net: Network, _ account: String) async throws -> [[UInt8]] {
        let answer = SafeABI.hexBytes(try await ethCall(net, to: YourAccount7579.smartSession,
                                                        data: YourAccount7579.permissionIdsCall(account: account))) ?? []
        guard answer.count >= 64 else { return [] }
        let count = answer[32..<64].reduce(0) { $0 << 8 | Int($1) }
        guard count < 4096, answer.count >= 64 + count * 32 else { return [] }
        return (0..<count).map { Array(answer[(64 + $0 * 32)..<(96 + $0 * 32)]) }
    }

    /// What the keys chosen at Create add to the operation that opens the
    /// account on `net`: the recovery key, the Signer, and both
    /// keys required, last, while this phone alone still signs. Nil
    /// when nothing was chosen.
    static func setupCalls(_ net: Network, _ account: String) async throws -> [YourAccountOp.Call]? {
        let choice = YourAccountSetup.choice(for: account) ?? YourAccountSetup.Choice()
        var calls: [YourAccountOp.Call] = []
        // The recovery key rides whenever this phone holds one, chosen at
        // Create or set up later in Security: a network opened after the key
        // was made would otherwise open without it, and Security's Finish
        // would spend a fee there for what the opening send could carry.
        if let key = YourAccountRecovery.publicKey(for: account) {
            let signer = try await recoverySigner(x: key.x, y: key.y)
            calls += YourAccountOp.addRecoveryCalls(account: account, x: key.x, y: key.y, signer: signer, threshold: 1)
        }
        if let owner = choice.signer {
            calls.append(YourAccountOp.addOwnerCall(account: account, owner: owner, threshold: 1))
            // Required at Create: both keys, last, while this
            // phone alone still signs. No allowance: it is retired.
            if choice.required {
                calls.append(YourAccountOp.Call(operation: 0, to: account, value: YourAccount.w(0),
                                                data: YourAccount.sel("changeThreshold(uint256)") + YourAccount.w(2)))
            }
        }
        return calls.isEmpty ? nil : calls
    }

    // MARK: - The co-signer

    /// The account's Signers on `net`: owners whose key someone holds —
    /// neither this phone's shared passkey signer nor a recovery key's
    /// contract, nor a key exported from this phone, which no
    /// wallet here is asked to sign with.
    static func signers(_ net: Network, _ account: String) async throws -> [String] {
        let asked = try await owners(net, account).filter { owner in
            owner.caseInsensitiveCompare(YourAccount.sharedSigner) != .orderedSame
                && !YourAccountExport.isExported(owner, for: account)
        }
        // Every owner's code at once, in the account's order.
        let contract = try await withThrowingTaskGroup(of: (Int, Bool).self) { group in
            for (i, owner) in asked.enumerated() { group.addTask { (i, try await isContract(net, owner)) } }
            var found: [Int: Bool] = [:]
            for try await (i, c) in group { found[i] = c }
            return found
        }
        return asked.indices.filter { contract[$0] == false }.map { asked[$0] }
    }

    /// Turning it off: every session removed and one key again — both sign it.
    static func turnOffLimit(on net: Network, coSigner: CoSigner, reason: String,
                             stage: @escaping @Sendable (Stage) async -> Void) async throws -> Sent {
        guard let account = YourAccountKey.address else {
            throw Failure(message: String(localized: "There is no account on this iPhone"))
        }
        await stage(.preparing)
        var calls = try await sessionIds(net, account).map(YourAccount7579.removeSessionCall)
        calls.append(YourAccountOp.Call(operation: 0, to: account, value: YourAccount.w(0),
                                        data: YourAccount.sel("changeThreshold(uint256)") + YourAccount.w(1)))
        let (signerIndex, device) = try await deviceSigner(net, account, deployed: true)
        let next = try YourAccountKey.nextKey(after: signerIndex)
        guard let nextKey = YourAccountKey.publicKey(next) else {
            throw Failure(message: String(localized: "This send could not be written"))
        }
        let outcome = try await operate(net, account: account, deployed: true, calls: calls,
                                        rotateTo: nextKey, payments: [], signer: device, coSigner: coSigner,
                                        reason: reason, stage: stage)
        return Sent(outcome: await settle(outcome, net, account, next: next, x: nextKey.x), network: net)
    }

    /// **OFF WITHOUT THE CO-SIGNER (user: "user should be able to
    /// just turn off cosigner and do it").** The same calls as
    /// `turnOffLimit`, signed by the two owners this iPhone holds: its own
    /// key through the shared signer and the recovery key through its
    /// passkey signer. Two owners pass threshold 2; the co-signer is never
    /// asked. Refused where the recovery key is not an owner.
    static func turnOffAlone(on net: Network, reason: String, context: LAContext? = nil,
                             report: @escaping @Sendable (String) -> Void = { _ in },
                             stage: @escaping @Sendable (Stage) async -> Void) async throws -> Sent {
        guard let account = YourAccountKey.address,
              let key = YourAccountRecovery.publicKey(for: account) else {
            throw Failure(message: String(localized: "This iPhone holds no recovery key for this account"))
        }
        await stage(.preparing)
        let owner = try await recoverySigner(x: key.x, y: key.y)
        guard try await recoveryState(net, account, signer: owner) == .added else {
            throw Failure(message: String(localized: "Your recovery key is not on \(net.name)"))
        }
        var calls = try await sessionIds(net, account).map(YourAccount7579.removeSessionCall)
        calls.append(YourAccountOp.Call(operation: 0, to: account, value: YourAccount.w(0),
                                        data: YourAccount.sel("changeThreshold(uint256)") + YourAccount.w(1)))
        let (signerIndex, device) = try await deviceSigner(net, account, deployed: true)
        let next = try YourAccountKey.nextKey(after: signerIndex)
        guard let nextKey = YourAccountKey.publicKey(next) else {
            throw Failure(message: String(localized: "This send could not be written"))
        }
        let recovery = Signer(owner: owner, x: key.x, y: key.y) { digest, reason in
            do { return try await YourAccountRecovery.sign(digest, for: account, reason: reason, context: context) }
            catch { throw Failure(message: String(localized: "Your recovery key was not confirmed, so nothing was sent")) }
        }
        let outcome = try await operate(net, account: account, deployed: true, calls: calls,
                                        rotateTo: nextKey, payments: [], signer: device, alsoSigner: recovery,
                                        reason: reason, report: report, stage: stage)
        return Sent(outcome: await settle(outcome, net, account, next: next, x: nextKey.x), network: net)
    }

    /// **CO-SIGNER REQUIRED (user, 2026-10-27: "we should just turn cosigner
    /// on or off"; the spend limit's allowance retired).** Every send and swap
    /// needs both keys on `net`: from one key this phone alone raises it; an
    /// allowance still standing has its sessions removed, which both
    /// keys sign. Nil when nothing was to change.
    static func requireCoSigner(on net: Network, coSigner: CoSigner?, reason: String,
                                stage: @escaping @Sendable (Stage) async -> Void) async throws -> Sent? {
        guard let account = YourAccountKey.address else {
            throw Failure(message: String(localized: "There is no account on this iPhone"))
        }
        await stage(.preparing)
        let keys = try await threshold(net, account)
        let sessions = try? await sessionIds(net, account)
        var calls = sessions?.map(YourAccount7579.removeSessionCall) ?? []
        if keys < 2 {
            calls.append(YourAccountOp.Call(operation: 0, to: account, value: YourAccount.w(0),
                                            data: YourAccount.sel("changeThreshold(uint256)") + YourAccount.w(2)))
        }
        guard !calls.isEmpty else { return nil }
        let (signerIndex, device) = try await deviceSigner(net, account, deployed: true)
        let next = try YourAccountKey.nextKey(after: signerIndex)
        guard let nextKey = YourAccountKey.publicKey(next) else {
            throw Failure(message: String(localized: "This send could not be written"))
        }
        let outcome = try await operate(net, account: account, deployed: true, calls: calls,
                                        rotateTo: nextKey, payments: [], signer: device,
                                        coSigner: keys < 2 ? nil : coSigner, reason: reason, stage: stage)
        return Sent(outcome: await settle(outcome, net, account, next: next, x: nextKey.x), network: net)
    }

    /// Safe's 7579 adapter onto a network that lacks it —
    /// Rhinestone's OWN publish transaction from Ethereum, read off
    /// Ethereum and replayed through Safe's singleton factory, refused unless
    /// it lands at the adapter's address (the address commits to the code,
    /// so it is the audited adapter, byte for byte). Anyone may send it; the
    /// account sends it as one call, creating itself there first if it must.
    /// Throwaway-only outside a simulation.
    static func publishAdapter(on net: Network, reason: String, dryRun: Bool,
                               report: @escaping @Sendable (String) -> Void = { _ in },
                               stage: @escaping @Sendable (Stage) async -> Void) async throws -> Sent {
        guard let account = YourAccountKey.address else {
            throw Failure(message: String(localized: "There is no account on this iPhone"))
        }
        guard dryRun || throwaway(account) else {
            throw Failure(message: String(localized: "A spend limit is not available yet"))
        }
        await stage(.preparing)
        if try await isContract(net, YourAccount7579.adapter) {
            report("already published")
            return Sent(outcome: .landed(transaction: nil, rotated: false), network: net)
        }
        guard let tx = try await rpc(YourAccountOp.ethereum, "eth_getTransactionByHash", [YourAccount7579.publishTransaction]) as? [String: Any],
              let to = tx["to"] as? String, WalletWatch.sameAddress(to, YourAccount7579.singletonFactory),
              let input = (tx["input"] as? String).flatMap(SafeABI.hexBytes),
              let lands = YourAccount7579.publishedAddress(input), WalletWatch.sameAddress(lands, YourAccount7579.adapter) else {
            throw Failure(message: String(localized: "This send could not be written"))
        }
        report("publish: \(input.count) bytes, lands at \(lands)")
        let deployed = try await isDeployed(net, account)
        let (signerIndex, device) = try await deviceSigner(net, account, deployed: deployed)
        let next = try YourAccountKey.nextKey(after: signerIndex)
        guard let nextKey = YourAccountKey.publicKey(next) else {
            throw Failure(message: String(localized: "This send could not be written"))
        }
        let call = YourAccountOp.Call(operation: 0, to: YourAccount7579.singletonFactory, value: YourAccount.w(0), data: input)
        let outcome = try await operate(net, account: account, deployed: deployed, calls: [call],
                                        rotateTo: nextKey, payments: [], signer: device, reason: reason,
                                        dryRun: dryRun, report: report, stage: stage)
        return Sent(outcome: await settle(outcome, net, account, next: next, x: nextKey.x), network: net)
    }

    static func recoveryState(_ net: Network, _ account: String, signer: String) async throws -> RecoveryState {
        guard try await isDeployed(net, account) else { return .notThere }
        let all = try await owners(net, account)
        return all.contains { $0.caseInsensitiveCompare(signer) == .orderedSame } ? .added : .missing
    }

    /// Put the recovery key on `net`: one operation, signed by this phone,
    /// that creates the account there when it is not there yet, deploys the
    /// recovery key's signer, adds it as an owner and moves to the next key.
    static func addRecovery(on net: Network, reason: String,
                            stage: @escaping @Sendable (Stage) async -> Void) async throws -> Sent {
        guard let account = YourAccountKey.address else {
            throw Failure(message: String(localized: "There is no account on this iPhone"))
        }
        let key = try YourAccountRecovery.make(for: account)
        let signer = try await recoverySigner(x: key.x, y: key.y)
        await stage(.preparing)
        let deployed = try await isDeployed(net, account)
        let (signerIndex, device) = try await deviceSigner(net, account, deployed: deployed)
        let next = try YourAccountKey.nextKey(after: signerIndex)
        guard let nextKey = YourAccountKey.publicKey(next) else {
            throw Failure(message: String(localized: "This send could not be written"))
        }
        let outcome = try await operate(net, account: account, deployed: deployed,
                                        calls: YourAccountOp.addRecoveryCalls(account: account, x: key.x, y: key.y, signer: signer,
                                                                              threshold: deployed ? try await threshold(net, account) : 1),
                                        rotateTo: nextKey, payments: [], signer: device,
                                        reason: reason, stage: stage)
        return Sent(outcome: await settle(outcome, net, account, next: next, x: nextKey.x), network: net)
    }

    /// Add a key held outside Casberi on `net`: one operation,
    /// signed by this iPhone, creating the account there when it is not there
    /// yet, that makes `owner` an owner at threshold 1 and moves to the next
    /// key. Refused for anything but a plain address — a contract (an
    /// exchange's deposit address is often one) cannot sign for a Safe.
    static func addOutsideKey(_ owner: String, on net: Network, reason: String,
                              stage: @escaping @Sendable (Stage) async -> Void) async throws -> Sent {
        guard let account = YourAccountKey.address else {
            throw Failure(message: String(localized: "There is no account on this iPhone"))
        }
        guard owner.caseInsensitiveCompare(account) != .orderedSame else {
            throw Failure(message: String(localized: "That is your account's own address"))
        }
        await stage(.preparing)
        if try await isContract(net, owner) {
            throw Failure(message: String(localized: "That's a contract on \(net.name), not your wallet"))
        }
        let deployed = try await isDeployed(net, account)
        if deployed, try await owners(net, account).contains(where: { $0.caseInsensitiveCompare(owner) == .orderedSame }) {
            return Sent(outcome: .landed(transaction: nil, rotated: false), network: net)
        }
        let (signerIndex, device) = try await deviceSigner(net, account, deployed: deployed)
        let next = try YourAccountKey.nextKey(after: signerIndex)
        guard let nextKey = YourAccountKey.publicKey(next) else {
            throw Failure(message: String(localized: "This send could not be written"))
        }
        let outcome = try await operate(net, account: account, deployed: deployed,
                                        calls: [YourAccountOp.addOwnerCall(account: account, owner: owner,
                                                                           threshold: deployed ? try await threshold(net, account) : 1)],
                                        rotateTo: nextKey, payments: [], signer: device,
                                        reason: reason, stage: stage)
        return Sent(outcome: await settle(outcome, net, account, next: next, x: nextKey.x), network: net)
    }

    /// Take a plain-key owner off `net` (an exported key's
    /// Remove): one operation, signed by this phone, keeping the threshold.
    /// Already gone is done.
    static func removeOwnerKey(_ owner: String, on net: Network, reason: String,
                               stage: @escaping @Sendable (Stage) async -> Void) async throws -> Sent {
        guard let account = YourAccountKey.address else {
            throw Failure(message: String(localized: "There is no account on this iPhone"))
        }
        await stage(.preparing)
        guard try await isDeployed(net, account) else {
            return Sent(outcome: .landed(transaction: nil, rotated: false), network: net)
        }
        let all = try await owners(net, account)
        guard all.contains(where: { $0.caseInsensitiveCompare(owner) == .orderedSame }) else {
            return Sent(outcome: .landed(transaction: nil, rotated: false), network: net)
        }
        guard let call = YourAccountOp.removeOwnerCall(account: account, owners: all, owner: owner,
                                                       threshold: try await threshold(net, account)) else {
            throw Failure(message: String(localized: "This send could not be written"))
        }
        let (signerIndex, device) = try await deviceSigner(net, account, deployed: true)
        let next = try YourAccountKey.nextKey(after: signerIndex)
        guard let nextKey = YourAccountKey.publicKey(next) else {
            throw Failure(message: String(localized: "This send could not be written"))
        }
        let outcome = try await operate(net, account: account, deployed: true, calls: [call],
                                        rotateTo: nextKey, payments: [], signer: device,
                                        reason: reason, stage: stage)
        return Sent(outcome: await settle(outcome, net, account, next: next, x: nextKey.x), network: net)
    }

    /// Both keys for every operation the account's own owners sign:
    /// `signer` an owner and the threshold 2, signed by this
    /// phone while one key still suffices. Under a spend limit the session
    /// key still sends alone; everything else waits on the Signer too.
    /// Throwaway-only until the Signer's side is built.
    static func requireBoth(_ signer: String, on net: Network, reason: String, dryRun: Bool, coSigner: CoSigner? = nil,
                            report: @escaping @Sendable (String) -> Void = { _ in },
                            stage: @escaping @Sendable (Stage) async -> Void) async throws -> Sent {
        guard let account = YourAccountKey.address else {
            throw Failure(message: String(localized: "There is no account on this iPhone"))
        }
        guard dryRun || throwaway(account) else {
            throw Failure(message: String(localized: "A spend limit is not available yet"))
        }
        await stage(.preparing)
        guard try await isDeployed(net, account), try await accountEntry(net, account) == .adapter else {
            throw Failure(message: String(localized: "A spend limit is not available yet"))
        }
        if try await isContract(net, signer) {
            throw Failure(message: String(localized: "That's a contract on \(net.name), not your wallet"))
        }
        let isOwner = try await owners(net, account).contains { $0.caseInsensitiveCompare(signer) == .orderedSame }
        let call = isOwner
            ? YourAccountOp.Call(operation: 0, to: account, value: YourAccount.w(0),
                                 data: YourAccount.sel("changeThreshold(uint256)") + YourAccount.w(2))
            : YourAccountOp.Call(operation: 0, to: account, value: YourAccount.w(0),
                                 data: YourAccount.sel("addOwnerWithThreshold(address,uint256)") + YourAccount.w(signer) + YourAccount.w(2))
        let (signerIndex, device) = try await deviceSigner(net, account, deployed: true)
        let next = try YourAccountKey.nextKey(after: signerIndex)
        guard let nextKey = YourAccountKey.publicKey(next) else {
            throw Failure(message: String(localized: "This send could not be written"))
        }
        let outcome = try await operate(net, account: account, deployed: true, calls: [call],
                                        rotateTo: nextKey, payments: [], signer: device, coSigner: coSigner, reason: reason,
                                        dryRun: dryRun, report: report, stage: stage)
        return Sent(outcome: await settle(outcome, net, account, next: next, x: nextKey.x), network: net)
    }

    /// **ONE CIRCUIT FOR YOUR ACCOUNT ONLY (privacy pass 2026-12-18).**
    /// Helios reads over one fixed circuit; a read about another address
    /// (the Shield key, a co-signer, a Tacit account) going through it put
    /// those addresses beside yours at one exit. Those read from the node
    /// list instead, each on its own address's circuit.
    static func verifiesSubject(_ params: [Any]) -> Bool {
        guard let body = try? JSONSerialization.data(withJSONObject: ["params": params]) else { return false }
        let subject = TorRoute.isolationKey(url: "", body: body, host: "")
        guard subject.hasPrefix("0x"), subject.count == 42 else { return true }
        return subject == YourAccountKey.address?.lowercased()
    }

    /// Recovery on `net`: the recovery key alone moves the account to this
    /// phone's key `index`. The phone it moves away from stops signing there.
    static func recover(on net: Network, to index: Int, reason: String,
                        stage: @escaping @Sendable (Stage) async -> Void) async throws -> Sent {
        guard let account = YourAccountKey.address,
              let key = YourAccountRecovery.publicKey(for: account),
              let target = YourAccountKey.publicKey(index) else {
            throw Failure(message: String(localized: "This iPhone holds no recovery key for this account"))
        }
        // **ON THE SAME PHONE, RECOVERY WAITS (security review 2026-12-18).**
        // A phone that already held this account's keys and now asks the
        // recovery key to move it here is the stolen-phone shape: a watched
        // passcode resets Face ID, the old key dies, "Move here" appears.
        // There the move opens 48 hours after it was first asked, time for
        // the owner to act from elsewhere. A new phone (its first key here
        // is key 0) moves at once.
        if index > 0, let opens = try await YourAccountRecovery.sameDeviceOpens() {
            throw Failure(message: String(localized: "Face ID changed, so moving here opens \(MoneyWait.said(opens)). Nothing moved."))
        }
        let signer = try await recoverySigner(x: key.x, y: key.y)
        await stage(.preparing)
        guard try await recoveryState(net, account, signer: signer) == .added else {
            throw Failure(message: String(localized: "Your recovery key is not on \(net.name)"))
        }
        let recovery = Signer(owner: signer, x: key.x, y: key.y) { digest, reason in
            try await YourAccountRecovery.sign(digest, for: account, reason: reason)
        }
        let outcome = try await operate(net, account: account, deployed: true,
                                        calls: [YourAccountOp.recoverCall(to: target)], rotateTo: nil,
                                        payments: [], signer: recovery, reason: reason, stage: stage)
        return Sent(outcome: await settle(outcome, net, account, next: index, x: target.x), network: net)
    }

    /// A landed operation's key change, read back from the shared signer.
    private static func settle(_ outcome: Sent.Outcome, _ net: Network, _ account: String, next: Int, x: [UInt8]) async -> Sent.Outcome {
        guard case .landed(let tx, _) = outcome else {
            // Unseen, its key change may be in already: read, so the next key is made.
            if case .pending = outcome { _ = await rotated(net, account, to: next, x: x) }
            return outcome
        }
        return .landed(transaction: tx, rotated: await rotated(net, account, to: next, x: x))
    }

    // MARK: - Round-ups to another network, through NEAR Intents

    /// A round-up's buy: `units` of the network's dollar, for
    /// `target`.
    struct RoundUpBuy: Equatable, Sendable {
        let units: String
        let target: RoundUps.Target
    }

    /// A deposit address for a round-up: send `currency` on
    /// `origin` to it and NEAR Intents delivers `target` to the account.
    /// `NearIntents.check` refuses an answer that names anyone else, another
    /// route or another amount.
    struct Deposit: Equatable, Sendable {
        let address: String
        let outUSD: Double?
        let feeUSD: Double?
        let seconds: Int?
    }

    static func depositAddress(from origin: Network, currency: String, to target: RoundUps.Target,
                               amount: String, account: String) async throws -> Deposit {
        try await depositAddress(fromChain: origin.chainId, currency: currency, to: target, amount: amount, account: account,
                                 name: origin.name)
    }

    static func depositAddress(fromChain chainId: Int, currency: String, to target: RoundUps.Target,
                               amount: String, account: String, name: String) async throws -> Deposit {
        try await NearIntents.depositAddress(fromChain: chainId, currency: currency, to: target,
                                             amount: amount, account: account, name: name)
    }

    /// One keyless GET, as JSON.
    static func fetchJSON(_ url: String) async -> Any? {
        guard let u = URL(string: url),
              let (data, http) = await IngestSupport.sendRequest(URLRequest(url: u), service: service),
              http.statusCode == 200 else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    /// The account's balance of `token` as a call a simulation can make
    /// mid-sequence: `balanceOf`, or Multicall3's `getEthBalance` for ETH
    /// (deployed at one address on every chain the account is on).
    private static func balanceCall(_ token: YourAccountOp.Token, of account: String) -> [String: Any] {
        if let contract = token.contract {
            return ["from": account, "to": contract,
                    "data": SafeABI.hex(YourAccount.sel("balanceOf(address)") + YourAccount.w(account))]
        }
        return ["from": account, "to": "0xcA11bde05977b3631167028862bE2a173976CA11",
                "data": SafeABI.hex(YourAccount.sel("getEthBalance(address)") + YourAccount.w(account))]
    }

    #if DEBUG
    /// `-moveSimulateETH <wei>`: the ETH the simulation pretends the account
    /// holds (a state override in `check`); nil when not asked.
    static var simulatedETH: String? {
        guard let wei = UserDefaults.standard.string(forKey: "moveSimulateETH"), !wei.isEmpty, wei.allSatisfy(\.isNumber) else { return nil }
        return wei
    }
    #endif

    /// One step of a transaction: its calls, and for a swap what it buys and
    /// the least it must pay.
    typealias Step = (calls: [YourAccountOp.Call], swap: (buy: YourAccountOp.Token, minimum: String)?)

    /// What running the calls said: the verdict Details
    /// draws, what each swap paid (nil for a send), and whether a swap's
    /// route paid less than its minimum.
    struct Simulated: Equatable, Sendable {
        var checked: YourAccountPreview.Checked
        var paid: [String?] = []
        var paysLess = false
    }

    /// **WHAT COMES BACK, PROVEN BEFORE FACE ID.** The
    /// account's calls, run in order by the network's own node
    /// (`eth_simulateV1`, as the account, against the real state), with the
    /// bought token's balance read around each swap. Never throws: a node
    /// that will not simulate is `notChecked`, a refused call `fails` with
    /// the token it was (`symbols`, by contract) and the node's reason.
    /// Measured 2026-10-24: every node of all three networks answers it, a
    /// revert as the call's `status 0x0` with `error.data`, a value the
    /// account lacks as a refusal of the whole block (-38014).
    static func check(_ net: Network, account: String, approvals: [YourAccountOp.Call], steps: [Step],
                      symbols: [String: String] = [:]) async -> Simulated {
        func json(_ c: YourAccountOp.Call) -> [String: Any] {
            // The value word as a JSON-RPC quantity: hex, no leading zeros.
            let digits = SafeABI.hex(c.value).dropFirst(2).drop { $0 == "0" }
            return ["from": account, "to": c.to, "value": "0x" + (digits.isEmpty ? "0" : String(digits)),
                    "data": SafeABI.hex(c.data)]
        }
        var calls: [[String: Any]] = approvals.map(json)
        // Which of the transaction's own calls each simulated call is (the
        // balance reads around a swap are none).
        var own: [Int?] = approvals.indices.map { $0 }
        var count = approvals.count
        var reads: [(before: Int, after: Int, minimum: String)?] = []
        for step in steps {
            if let swap = step.swap {
                let before = calls.count
                calls.append(balanceCall(swap.buy, of: account)); own.append(nil)
                for c in step.calls { calls.append(json(c)); own.append(count); count += 1 }
                let after = calls.count
                calls.append(balanceCall(swap.buy, of: account)); own.append(nil)
                reads.append((before, after, swap.minimum))
            } else {
                for c in step.calls { calls.append(json(c)); own.append(count); count += 1 }
                reads.append(nil)
            }
        }
        var block: [String: Any] = ["calls": calls]
        #if DEBUG
        // `-moveSimulateETH <wei>` (DEBUG): the simulation runs as
        // if the account held this much ETH, so a swap's preview can be seen
        // passing on a simulator with no funded account. A state override
        // only: nothing is held, and `transact` refuses to sign under it.
        if let wei = Self.simulatedETH, let word = SafeABI.word(uint256: wei) {
            let digits = SafeABI.hex(word).dropFirst(2).drop { $0 == "0" }
            block["stateOverrides"] = [account: ["balance": "0x" + (digits.isEmpty ? "0" : String(digits))]]
        }
        #endif
        let params: [Any] = [["blockStateCalls": [block], "validation": false], "latest"]
        let answer: Any
        do {
            answer = try await rpc(net, "eth_simulateV1", params)
        } catch let failure as Failure {
            // A value the account does not hold refuses the whole block.
            if failure.message.lowercased().contains("insufficient funds") {
                return Simulated(checked: .fails(call: nil, token: "ETH", reason: failure.message))
            }
            return Simulated(checked: .notChecked)
        } catch {
            return Simulated(checked: .notChecked)
        }
        guard let blocks = answer as? [[String: Any]],
              let results = blocks.first?["calls"] as? [[String: Any]], results.count == calls.count else {
            return Simulated(checked: .notChecked)
        }
        if let bad = results.firstIndex(where: { ($0["status"] as? String) != "0x1" }) {
            let error = results[bad]["error"] as? [String: Any]
            let target = (calls[bad]["to"] as? String)?.lowercased() ?? ""
            let reason = YourAccountPreview.revertReason(error?["data"] as? String) ?? (error?["message"] as? String)
            return Simulated(checked: .fails(call: own[bad], token: symbols[target], reason: reason))
        }
        func value(_ i: Int) -> String? {
            (results[i]["returnData"] as? String).flatMap { YourAccountOp.decimal(hexQuantity: String($0.prefix(66))) }
        }
        var paid: [String?] = []
        var least: (String, YourAccountOp.Token)?
        for (n, read) in reads.enumerated() {
            guard let read else { paid.append(nil); continue }
            guard let before = value(read.before), let after = value(read.after) else {
                return Simulated(checked: .notChecked)
            }
            let got = YourAccountOp.difference(after, before)
            guard YourAccountOp.atMost(read.minimum, got) else {
                return Simulated(checked: .fails(call: nil, token: nil, reason: String(localized: "Pays less than the exchange quoted")),
                                 paysLess: true)
            }
            paid.append(got)
            if let buy = steps[n].swap?.buy {
                least = (least.map { YourAccountOp.sum($0.0, read.minimum) } ?? read.minimum, buy)
            }
        }
        if let least { return Simulated(checked: .returnsAtLeast(least.0, least.1), paid: paid) }
        return Simulated(checked: .lands, paid: paid)
    }

    /// The simulation as signing reads it: a swap is refused unless it was
    /// checked and pays its minimum; a send the node refuses is
    /// refused, and one no node would check goes as before.
    static func require(_ s: Simulated, on net: Network, swaps: Bool) throws {
        switch s.checked {
        case .notChecked:
            if swaps { throw Failure(message: String(localized: "\(net.name) could not check this swap, so nothing was signed")) }
        case .fails:
            if s.paysLess { throw Failure(message: String(localized: "Exchange pays below its quote. Nothing signed"), settled: true) }
            throw Failure(message: String(localized: "This would fail on \(net.name), so nothing was signed"), settled: true)
        case .lands, .returnsAtLeast:
            break
        }
    }

    /// A swap the page describes: what is sold, for what, on one network.
    struct Swap: Equatable, Identifiable, Sendable {
        var id = UUID()
        let network: Network
        let sell: YourAccountOp.Token
        let buy: YourAccountOp.Token
        let amount: String
        /// The quote the page showed; the pools are asked afresh at signing.
        let quote: YourAccountSwap.Quote
        /// Where what it buys arrives, when that is another network: Across
        /// carries it. Nil for a swap on `network` itself.
        var to: Network? = nil
        /// Someone else is paid what crosses: their address on
        /// `to`, and the name To read it under.
        var payee: String? = nil
        var payeeName: String? = nil

        /// To another network.
        var crosses: Bool { to.map { $0 != network } ?? false }
    }

    /// One thing in a transaction: a send or a swap (batch swaps).
    enum Item: Equatable, Identifiable, Sendable {
        case send(YourAccountOp.Payment)
        case swap(Swap)
        var id: UUID {
            switch self {
            case .send(let p): p.id
            case .swap(let s): s.id
            }
        }
        var network: Network {
            switch self {
            case .send(let p): p.network
            case .swap(let s): s.network
            }
        }
    }

    struct Transacted: Equatable {
        let sent: Sent
        /// What each swap paid the account, in the batch's order (nil for a
        /// send): measured after landing when one swap bought that token,
        /// else the simulation's figure.
        var bought: [String?] = []
        /// The round-up's buy did not go with this send — the session key
        /// signed it alone, or no pool would buy — so its change keeps
        /// counting.
        var roundUpWaits = false
        /// A swap to another network it sent, as the Wallet keeps it.
        var crossing: YourAccountAcross.Crossing? = nil
        /// Round-ups into your private balance rode this operation.
        var rode = false
    }

    /// One transaction, assembled and simulated, everything but its gas and
    /// its signature: what Details previews and what Face ID
    /// signs are built by this one function, so they cannot drift apart.
    struct Assembled {
        let items: [Item]
        let net: Network
        let account: String
        /// Every call in order: approvals, the steps, the keys
        /// chosen at Create. The key change is added by the operation.
        var calls: [YourAccountOp.Call]
        /// The same, in words, the key change last (`YourAccountPreview`).
        var words: [YourAccountPreview.Step]
        let payments: [YourAccountOp.Payment]
        let approvals: [YourAccountPreview.Approval]
        /// What each swap sells and where, from the quote signed.
        let sold: [YourAccountPreview.Sold]
        let steps: [Step]
        var simulated: Simulated
        let deployed: Bool
        /// " · and your keys" when the operation opens the account.
        let reasonTail: String
        let signerIndex: Int
        let next: Int
        let nextKey: (x: [UInt8], y: [UInt8])
        let signer: Signer
        /// A round-up's buy that no pool would make: the send goes, and the
        /// change keeps counting.
        var roundUpWaits = false
        /// A swap to another network: the note the Wallet keeps,
        /// and whether ETH was proven to arrive as ETH (nil: not asked, or
        /// the node would not simulate).
        var crossing: YourAccountAcross.Crossing? = nil
        var arrives: Bool? = nil

        /// The network's dollar this transaction's swaps leave in the account
        /// at least, each at its minimum: what can pay a fee taken
        /// after the send. None when it crosses to another network, since
        /// what its swap buys there leaves.
        var dollarIn: String { Self.dollarIn(steps, dollar: YourAccountOp.dollar(on: net), crossing: crossing != nil) }

        static func dollarIn(_ steps: [Step], dollar: YourAccountOp.Token, crossing: Bool) -> String {
            guard !crossing, let contract = dollar.contract?.lowercased() else { return "0" }
            return steps.compactMap(\.swap).filter { $0.buy.contract?.lowercased() == contract }
                .reduce("0") { YourAccountOp.sum($0, $1.minimum) }
        }

        /// What its own swaps leave in the account at least, by contract: a
        /// send after them spends it, though none is held yet.
        var tokensIn: [String: String] {
            guard crossing == nil else { return [:] }
            return steps.compactMap(\.swap).reduce(into: [:]) { sums, swap in
                guard let contract = swap.buy.contract?.lowercased() else { return }
                sums[contract] = YourAccountOp.sum(sums[contract] ?? "0", swap.minimum)
            }
        }

        /// Whether signing must have a simulation that answered: any swap,
        /// and any crossing.
        var mustCheck: Bool { steps.contains { $0.swap != nil } || crossing != nil }
    }

    /// **EVERY SEND AND SWAP IN ONE OPERATION.** Each swap
    /// is quoted afresh off the pools and its calls checked (`YourAccountSwap.
    /// checked`: the network's pinned routers, exactly the amount sold);
    /// approvals go first, once per token for the sum; then the sends and
    /// swaps in the page's order and the key change. Before Face ID the whole
    /// of it is simulated (sends too) and refused unless every
    /// call succeeds and every swap pays its minimum. The pool settles in the
    /// same transaction, so a landed operation is a finished swap.
    ///
    /// **WHAT DETAILS SHOWED IS WHAT IS SIGNED.** A preview of
    /// these same items, made under a minute ago on the same route, is signed
    /// as it stands — its quotes, its gas, its hash — after its simulation is
    /// run once more; anything older is assembled and priced afresh, and so is
    /// one whose swap would return less than Face ID named.
    static func transact(_ items: [Item], reason: String, dryRun: Bool = false, coSigner: CoSigner? = nil,
                         roundUp: RoundUpBuy? = nil,
                         ride: [(to: String, data: String, value: String)] = [],
                         report: @escaping @Sendable (String) -> Void = { _ in },
                         stage: @escaping @Sendable (Stage) async -> Void) async throws -> Transacted {
        guard let net = items.first?.network, items.allSatisfy({ $0.network == net }) else {
            throw Failure(message: String(localized: "One transaction sends on one network"))
        }
        guard let account = YourAccountKey.address else {
            throw Failure(message: String(localized: "There is no account on this iPhone"))
        }
        #if DEBUG
        if simulatedETH != nil {
            throw Failure(message: "A pretended balance (-moveSimulateETH) signs nothing")
        }
        #endif
        await stage(.preparing)
        let route: Prepared.Signs = coSigner == nil ? .owner : .bothKeys
        // A riding deposit makes a different operation from the preview's.
        let kept = ride.isEmpty ? await Prepared.take(items, roundUp: roundUp, route: route) : nil
        var a: Assembled
        var approvalCount = 0
        // **THE PREVIEW'S RECHECK RUNS BESIDE THE OPERATION'S OWN READS**
        // , and Face ID waits for it: nothing is signed that the
        // simulation refused, and nothing waits on it that need not.
        var recheck: Task<Simulated, Never>?
        if let kept, let held = kept.assembled, paysWhatWasSaid(held.assembled, items) {
            approvalCount = held.approvalCount
            // The preview's own calls, checked once more against the state now.
            recheck = Task {
                await check(net, account: account, approvals: Array(held.calls.prefix(held.approvalCount)),
                            steps: held.steps, symbols: held.symbols)
            }
            a = held.assembled
            report("signing the preview from \(Int(Date().timeIntervalSince(kept.made)))s ago")
        } else {
            let parts = try await assemble(items, account: account, roundUp: roundUp, holding: items.count == 1, report: report)
            a = parts.assembled
            approvalCount = parts.approvalCount
            #if DEBUG
            // The gas dry run's empty account cannot send even 1 wei, and
            // sends nothing: its simulation's verdict is not what it measures.
            if !(dryRun && pretendsUSDC) { try require(a.simulated, on: net, swaps: a.mustCheck) }
            #else
            try require(a.simulated, on: net, swaps: a.mustCheck)
            #endif
        }
        // **ROUND-UPS INTO YOUR PRIVATE BALANCE RIDE THIS OPERATION.**
        // The batch's calls (the keystore the first time, USDC's
        // approval, ppUSDC's router) join the send's in ONE Face ID
        // operation, and the whole of it is simulated again with them before
        // anything is signed. **A RIDE THAT DOES NOT CHECK OUT IS DROPPED,
        // NEVER THE SEND (the review of 2026-10-26, finding 5):** the send
        // itself already passed its own simulation above, so a ride the node
        // refuses, or would not simulate, or could not be written, leaves
        // the operation as it was — the send goes alone and the change keeps
        // counting (`Transacted.rode` false).
        var rode = false
        if !ride.isEmpty {
            switch await Self.rideVerdict(ride, check: { extra in
                await check(net, account: account, approvals: Array(a.calls.prefix(approvalCount)),
                            steps: a.steps + [(calls: Array(a.calls.dropFirst(approvalCount + a.steps.reduce(0) { $0 + $1.calls.count })) + extra, swap: nil)])
            }) {
            case .rides(let extra):
                a.calls += extra
                rode = true
                report("a private round-up rides: \(extra.count) calls")
            case .dropped(let why):
                report("the private round-up was dropped (\(why)); the send goes alone")
                NSLog("roundUpsPrivate| ride dropped | %@ | the send goes alone", why)
            }
        }
        // ETH sent to another network must be proven to arrive as ETH: the
        // handler's message run on the receiving network.
        // So must a swap on arrival: the handler and the swap run there.
        if let crossing = a.crossing, a.sold.contains(where: { $0.across.map(YourAccountAcross.viaHandler) == true }),
           a.arrives != true {
            throw Failure(message: String(localized: "Could not check that \(crossing.symbol) arrives on \(YourAccountAcross.networkName(crossing.to)), so nothing was signed"))
        }
        let swaps = a.steps.compactMap(\.swap)
        // Kept before Face ID, and only once the recheck has passed
        // (a kept preview's recheck now runs beside the reads, and a
        // refused one must leave no crossing or buy behind).
        let crossingNow = a.crossing, waits = a.roundUpWaits
        let keepBeforeFaceID: @Sendable () -> Void = {
            // The crossing is kept before Face ID, so the Wallet shows it however
            // the app is left; it gets its transaction once it lands.
            if let crossing = crossingNow, !dryRun { YourAccountAcross.note(crossing) }
            // An exchange buy is known later by its own transaction:
            // kept before Face ID, so a send that lands while the app is away
            // still reads as the buy.
            if let roundUp, !dryRun, !waits, roundUp.target.onExchanges(from: net.chainId) {
                RoundUps.noteSwapBuy(account: account, network: YourAccountOp.appName(net) ?? net.name, dollar: net.dollar, units: roundUp.units,
                                     target: roundUp.target)
            }
        }
        report("simulated: \(a.simulated.paid.compactMap { $0 }.joined(separator: ", "))")

        // What the bought tokens hold now, to measure what landed: read at
        // once, beside the operation's reads, and in hand before Face ID.
        var bought: [YourAccountOp.Token] = []
        for buy in swaps.map(\.buy) where !bought.contains(where: { ($0.contract ?? "") == (buy.contract ?? "") }) { bought.append(buy) }
        let beforeRead = Task {
            await withTaskGroup(of: (String, String).self) { group in
                for buy in bought { group.addTask { (buy.contract ?? "", await balance(net, buy, of: account) ?? "0") } }
                var out: [String: String] = [:]
                for await (key, units) in group { out[key] = units }
                return out
            }
        }
        report("account=\(account) deployed=\(a.deployed) signer=key\(a.signerIndex) next=key\(a.next) swaps=\(swaps.count)")
        let mustCheck = a.mustCheck
        let recheckTask = recheck
        // Done with by Face ID; a send refused before it leaves them asking nothing.
        defer {
            recheckTask?.cancel()
            beforeRead.cancel()
        }
        // The co-signer's sheet says what it is asked for, by its amount only
        // when nothing else rides on the signature.
        let about = SignerAbout.of(items, words: reason + a.reasonTail,
                                   alone: a.reasonTail.isEmpty && ride.isEmpty && roundUp == nil)
        let outcome = try await operate(net, account: account, deployed: a.deployed, calls: a.calls,
                                        rotateTo: a.nextKey, payments: a.payments, signer: a.signer, coSigner: coSigner, about: about,
                                        reason: reason + a.reasonTail, dryRun: dryRun, pinned: kept?.op,
                                        pinnedAnswer: kept?.moduleAnswer,
                                        beforeSigning: {
                                            if let recheckTask { try require(await recheckTask.value, on: net, swaps: mustCheck) }
                                            _ = await beforeRead.value
                                            keepBeforeFaceID()
                                        },
                                        usdcIn: a.dollarIn, tokensIn: a.tokensIn,
                                        report: report, stage: stage)
        if let recheck { a.simulated = await recheck.value }
        let before = await beforeRead.value
        let sent = Sent(outcome: await settle(outcome, net, account, next: a.next, x: a.nextKey.x), network: net)
        var crossing = a.crossing
        if var c = crossing, case .landed(let tx, _) = sent.outcome, let tx {
            c.tx = tx
            YourAccountAcross.update(c.id) { $0.tx = tx }
            crossing = c
        }
        guard case .landed = sent.outcome, !swaps.isEmpty else {
            return Transacted(sent: sent, bought: a.simulated.paid, roundUpWaits: a.roundUpWaits, crossing: crossing, rode: rode)
        }
        // A token bought by one swap alone: what actually arrived, every
        // token read at once.
        var paid = a.simulated.paid
        let alone = a.steps.enumerated().compactMap { i, step -> (Int, YourAccountOp.Token)? in
            guard let swap = step.swap, swaps.filter({ ($0.buy.contract ?? "") == (swap.buy.contract ?? "") }).count == 1 else { return nil }
            return (i, swap.buy)
        }
        let now = await withTaskGroup(of: (Int, String?).self) { group in
            for (i, token) in alone { group.addTask { (i, await balance(net, token, of: account)) } }
            var out: [Int: String] = [:]
            for await (i, units) in group { if let units { out[i] = units } }
            return out
        }
        for (i, token) in alone {
            guard let then = before[token.contract ?? ""], let held = now[i] else { continue }
            let arrived = YourAccountOp.difference(held, then)
            if arrived != "0" { paid[i] = arrived }
        }
        return Transacted(sent: sent, bought: paid, roundUpWaits: a.roundUpWaits, crossing: crossing, rode: rode)
    }

    /// Whether a round-up ride joins the operation (finding 5): its calls
    /// written, then the whole simulated with them (`check`); the verdict is
    /// `RoundUps.rideVerdict`'s, so a refusal or an unchecked ride drops it.
    enum Ride { case rides([YourAccountOp.Call]), dropped(String) }

    static func rideVerdict(_ ride: [(to: String, data: String, value: String)],
                            check: ([YourAccountOp.Call]) async -> Simulated) async -> Ride {
        var extra: [YourAccountOp.Call] = []
        for c in ride {
            guard SafeABI.word(address: c.to) != nil, let data = SafeABI.hexBytes(c.data),
                  let value = SafeABI.word(uint256: c.value) else {
                return .dropped(RoundUps.rideVerdict(written: false, checked: .notChecked).why ?? "not written")
            }
            extra.append(.init(operation: 0, to: c.to, value: value, data: data))
        }
        let simulated = await check(extra)
        let checked: RoundUps.RideCheck = switch simulated.checked {
        case .lands, .returnsAtLeast: simulated.paysLess ? .fails : .lands
        case .fails: .fails
        case .notChecked: .notChecked
        }
        let verdict = RoundUps.rideVerdict(written: true, checked: checked)
        if let why = verdict.why { return .dropped(why) }
        return .rides(extra)
    }

    /// What `assemble` hands back beside the transaction: how many of its
    /// calls are approvals, and which token each contract is, so a kept
    /// preview can be simulated again exactly.
    struct AssembledParts {
        let assembled: Assembled
        let approvalCount: Int
        let symbols: [String: String]
        var calls: [YourAccountOp.Call] { assembled.calls }
        var steps: [Step] { assembled.steps }
    }

    /// The calls of one transaction, simulated, with its words. Every swap
    /// is quoted afresh off the pools, for the preview as for signing, so a kept
    /// preview's quotes are never older than the preview (`Prepared.lifetime`).
    /// `holding`: for signing one swap, whose Face ID names the least it
    /// returns, so that least is kept or nothing is signed. Several in one
    /// transaction are named by their count, and each keeps its new minimum.
    static func assemble(_ items: [Item], account: String, roundUp: RoundUpBuy?, holding: Bool = false,
                         report: @escaping @Sendable (String) -> Void = { _ in }) async throws -> AssembledParts {
        guard let net = items.first?.network else {
            throw Failure(message: String(localized: "One transaction sends on one network"))
        }
        typealias Words = YourAccountPreview
        func figure(_ units: String, _ token: YourAccountOp.Token) -> String { YourAccountOp.spoken(units, decimals: token.decimals) }
        var payments: [YourAccountOp.Payment] = []
        var approvals: [(token: String, spender: String, amount: String)] = []
        var steps: [Step] = []
        var stepWords: [Words.Step] = []
        var symbols: [String: String] = [:]
        var sold: [YourAccountPreview.Sold] = []
        var crossing: YourAccountAcross.Crossing?
        var arrives: Bool?
        // The arrival's proof runs on the other network beside the rest of
        // the assembly and the simulation; it is awaited with the simulation.
        var arriving: Task<Bool?, Never>?
        for item in items {
            switch item {
            case .swap(let s) where s.crosses:
                // **TO ANOTHER NETWORK, THROUGH ACROSS.** Alone in
                // its transaction (Move keeps it so), so the Wallet can show
                // the whole transaction as the one crossing.
                guard items.count == 1, let dest = s.to else {
                    throw Failure(message: String(localized: "A swap to another network goes alone"))
                }
                let quote = try await crossQuote(net, to: dest, sell: s.sell, buy: s.buy, amount: s.amount, account: account,
                                                 payee: s.payee, holding: holding ? s.quote : nil)
                guard let leg = quote.across, leg.payee?.lowercased() == s.payee?.lowercased() else { throw Failure(message: String(localized: "This swap could not be written")) }
                let crossCount = leg.asset == .eth ? 1 : 2
                guard quote.calls.count >= crossCount else { throw Failure(message: String(localized: "This swap could not be written")) }
                let swapCalls = Array(quote.calls.dropLast(crossCount))
                let crossCalls = Array(quote.calls.suffix(crossCount))
                let bridged = YourAccountAcross.token(leg.asset, on: net)
                if let route = quote.route {
                    // Swapped first into what crosses, by the pools; only the
                    // swap's minimum crosses, and the simulation holds the
                    // swap to it.
                    let first = YourAccountSwap.Quote(sellAmount: s.amount, buyAmount: leg.inputAmount, minimumBuy: leg.inputAmount,
                                                      route: route, calls: swapCalls)
                    guard let checked = YourAccountSwap.checked(first, sell: s.sell, amount: s.amount, chainId: net.chainId) else {
                        throw Failure(message: String(localized: "This swap could not be written"))
                    }
                    let calls = checked.calls.compactMap(YourAccountSwap.accountCall)
                    guard calls.count == checked.calls.count else { throw Failure(message: String(localized: "This swap could not be written")) }
                    approvals += checked.approvals
                    steps.append((calls, (bridged, leg.inputAmount)))
                    stepWords.append(Words.swap(figure(s.amount, s.sell), s.sell.symbol, atLeast: figure(leg.inputAmount, bridged),
                                                bridged.symbol, on: route.venue.exchange))
                } else if !swapCalls.isEmpty || s.sell != bridged {
                    throw Failure(message: String(localized: "This swap could not be written"))
                }
                guard let checked = YourAccountAcross.checked(crossCalls, leg: leg, account: account,
                                                              now: Int(Date().timeIntervalSince1970)) else {
                    throw Failure(message: String(localized: "Across asked for a different swap. Nothing signed"))
                }
                let calls = checked.calls.compactMap(YourAccountSwap.accountCall)
                guard calls.count == checked.calls.count else { throw Failure(message: String(localized: "This swap could not be written")) }
                approvals += checked.approvals
                steps.append((calls, nil))
                // What Across pays there: the token bought, or for a swap on
                // arrival the bridged token the handler swaps.
                let landing = YourAccountAcross.token(leg.asset, on: dest)
                let lands = leg.swap == nil ? s.buy : landing
                stepWords.append(Words.crossing(figure(leg.inputAmount, bridged), bridged.symbol, to: dest.name,
                                                arrives: figure(leg.outputAmount, lands), lands.symbol, back: net.name))
                if let there = leg.swap {
                    stepWords.append(Words.swap(figure(leg.outputAmount, landing), landing.symbol,
                                                atLeast: figure(there.minimum, there.buy), there.buy.symbol,
                                                on: String(localized: "\(there.route.venue.exchange) on \(dest.name)")))
                }
                sold.append(YourAccountPreview.Sold(token: s.sell, amount: s.amount, route: quote.route, across: leg))
                if let c = s.sell.contract { symbols[c.lowercased()] = s.sell.symbol }
                if let c = bridged.contract { symbols[c.lowercased()] = bridged.symbol }
                payments.append(.init(network: net, token: s.sell, amount: s.amount,
                                      to: YourAccountAcross.spoke(net.chainId) ?? account, toName: "Across"))
                let refund = leg.asset == .eth ? (contract: YourAccountSwap.book(net.chainId)?.weth ?? "", symbol: "WETH")
                                               : (contract: net.dollar.lowercased(), symbol: net.dollarSymbol)
                // A swap on arrival: its minimum until the arrival
                // is met, and the bridged token, exactly, if it falls back.
                let there = leg.swap
                let fallback = YourAccountAcross.bridged(leg.asset, on: dest.chainId)
                crossing = YourAccountAcross.Crossing(
                    id: UUID().uuidString, account: account.lowercased(), from: net.chainId, to: dest.chainId,
                    sold: "\(figure(s.amount, s.sell)) \(s.sell.symbol)", symbol: s.buy.symbol,
                    contract: s.buy.contract?.lowercased(), decimals: s.buy.decimals, outputUnits: there?.minimum ?? leg.outputAmount,
                    refundContract: refund.contract, refundSymbol: refund.symbol, inputUnits: leg.inputAmount,
                    fillDeadline: leg.fillDeadline, at: .now,
                    atLeast: there == nil ? nil : true, fallbackContract: there == nil ? nil : fallback,
                    fallbackSymbol: there == nil ? nil : (leg.asset == .eth ? "WETH" : landing.symbol),
                    fallbackDecimals: there == nil ? nil : landing.decimals, fallbackUnits: there == nil ? nil : leg.outputAmount,
                    refundDecimals: bridged.decimals == s.buy.decimals ? nil : bridged.decimals,
                    payee: s.payee?.lowercased(), payeeName: s.payeeName)
                // ETH's unwrap and a swap on arrival run on the other network:
                // proven there before Face ID.
                if YourAccountAcross.viaHandler(leg) {
                    let proving = leg
                    arriving = Task { await arrivalCheck(dest, leg: proving, account: account) }
                }
                report("across: \(leg.inputAmount) \(bridged.symbol) \(net.name)→\(dest.name) out=\(leg.outputAmount) fee=\(leg.feePips)pips")
            case .send(let p):
                guard let call = YourAccountOp.call(for: p) else {
                    throw Failure(message: String(localized: "This send could not be written"))
                }
                payments.append(p)
                steps.append(([call], nil))
                stepWords.append(Words.send(figure(p.amount, p.token), p.token.symbol, to: p.toName ?? Words.short(p.to)))
                if let c = p.token.contract { symbols[c.lowercased()] = p.token.symbol }
            case .swap(let s) where YourAccountSwap.wrap(sell: s.sell, buy: s.buy, chainId: net.chainId) != nil:
                // **WETH AND ETH, ONE FOR ONE.** One call to the
                // network's WETH, checked; the simulation holds it to exactly
                // what is sold coming back.
                let quote = try await swapQuote(net, sell: s.sell, buy: s.buy, amount: s.amount, account: account)
                guard let w = quote.wrap,
                      let checked = YourAccountSwap.checkedWrap(quote, sell: s.sell, buy: s.buy, amount: s.amount,
                                                                account: account, chainId: net.chainId) else {
                    throw Failure(message: String(localized: "This swap could not be written"))
                }
                let calls = checked.compactMap(YourAccountSwap.accountCall)
                guard calls.count == checked.count else { throw Failure(message: String(localized: "This swap could not be written")) }
                steps.append((calls, (s.buy, s.amount)))
                sold.append(YourAccountPreview.Sold(token: s.sell, amount: s.amount, route: nil, wrap: w))
                stepWords.append(Words.wrap(w, figure(s.amount, s.sell)))
                if let c = s.sell.contract { symbols[c.lowercased()] = s.sell.symbol }
                if let c = s.buy.contract { symbols[c.lowercased()] = s.buy.symbol }
                payments.append(.init(network: net, token: s.sell, amount: s.amount, to: checked[0].to, toName: nil))
            case .swap(let s):
                let quote = try await swapQuote(net, sell: s.sell, buy: s.buy, amount: s.amount, account: account,
                                                atLeast: holding ? s.quote.minimumBuy : nil)
                guard let checked = YourAccountSwap.checked(quote, sell: s.sell, amount: s.amount, chainId: net.chainId) else {
                    throw Failure(message: String(localized: "This swap could not be written"))
                }
                let calls = checked.calls.compactMap(YourAccountSwap.accountCall)
                guard calls.count == checked.calls.count else {
                    throw Failure(message: String(localized: "This swap could not be written"))
                }
                approvals += checked.approvals
                steps.append((calls, (s.buy, quote.minimumBuy)))
                sold.append(YourAccountPreview.Sold(token: s.sell, amount: s.amount, route: quote.route))
                stepWords.append(Words.swap(figure(s.amount, s.sell), s.sell.symbol,
                                            atLeast: figure(quote.minimumBuy, s.buy), s.buy.symbol,
                                            on: quote.exchange ?? "Uniswap"))
                if let c = s.sell.contract { symbols[c.lowercased()] = s.sell.symbol }
                // What leaves the account, for the balance check before any prompt.
                payments.append(.init(network: net, token: s.sell, amount: s.amount,
                                      to: quote.route?.venue.router ?? account, toName: nil))
            }
        }
        // Round-ups: what the change has reached, last,
        // its dollars counted with the sends' before any prompt. A token on
        // this network is bought on the exchanges, as Swap buys: quoted off
        // the pools, its calls checked, its approval summed with the rest and
        // its minimum held by the simulation. A token on another network is a
        // transfer to Relay's deposit address for the route. When no pool
        // will buy it, the send goes and the change keeps counting.
        var roundUpWaits = false
        if let roundUp {
            let dollar = YourAccountOp.dollar(on: net)
            symbols[net.dollar.lowercased()] = dollar.symbol
            if roundUp.target.onExchanges(from: net.chainId) {
                let buy = YourAccountOp.Token(symbol: roundUp.target.symbol, decimals: roundUp.target.decimals,
                                              contract: roundUp.target.contract)
                do {
                    let quote = try await swapQuote(net, sell: dollar, buy: buy, amount: roundUp.units, account: account)
                    guard let checked = YourAccountSwap.checked(quote, sell: dollar, amount: roundUp.units, chainId: net.chainId)
                    else { throw Failure(message: String(localized: "This swap could not be written")) }
                    let calls = checked.calls.compactMap(YourAccountSwap.accountCall)
                    guard calls.count == checked.calls.count else {
                        throw Failure(message: String(localized: "This swap could not be written"))
                    }
                    approvals += checked.approvals
                    steps.append((calls, (buy, quote.minimumBuy)))
                    sold.append(YourAccountPreview.Sold(token: dollar, amount: roundUp.units, route: quote.route))
                    stepWords.append(Words.roundUpSwap(figure(roundUp.units, dollar), dollar.symbol,
                                                       atLeast: figure(quote.minimumBuy, buy), buy.symbol,
                                                       on: quote.exchange ?? "Uniswap"))
                    payments.append(.init(network: net, token: dollar, amount: roundUp.units,
                                          to: quote.route?.venue.router ?? account, toName: nil))
                    report("roundUp: \(roundUp.units) swapped for \(roundUp.target.symbol) on \(quote.exchange ?? "?")")
                } catch let failure as Failure {
                    roundUpWaits = true
                    stepWords.append(Words.Step(words: String(localized: "Keeps the round-ups for your next send"),
                                                detail: failure.message))
                    report("roundUp: waits, \(failure.message)")
                }
            } else {
                // **A REFUSED ROUTE NEVER STOPS THE SEND (2026-12-09).** Relay
                // began refusing deposit addresses without a key, and the
                // throw took the whole send with it. Like a pool that will
                // not buy, the send goes and the change keeps counting.
                do {
                    let deposit = try await depositAddress(from: net, currency: net.dollar, to: roundUp.target,
                                                           amount: roundUp.units, account: account)
                    // So the landed send to it reads as this buy, never as spending.
                    RoundUps.noteDeposit(deposit.address, target: roundUp.target)
                    let payment = YourAccountOp.Payment(network: net, token: dollar, amount: roundUp.units,
                                                        to: deposit.address, toName: "NEAR Intents")
                    guard let call = YourAccountOp.call(for: payment) else {
                        throw Failure(message: String(localized: "This send could not be written"))
                    }
                    payments.append(payment)
                    steps.append(([call], nil))
                    stepWords.append(Words.roundUp(figure(roundUp.units, dollar), dollar.symbol,
                                                   buys: roundUp.target.symbol, on: roundUp.target.network))
                    report("roundUp: \(roundUp.units) to \(deposit.address) for \(roundUp.target.symbol) on \(roundUp.target.network)")
                } catch let failure as Failure {
                    roundUpWaits = true
                    stepWords.append(Words.Step(words: String(localized: "Keeps the round-ups for your next send"),
                                                detail: failure.message))
                    report("roundUp: waits, \(failure.message)")
                }
            }
        }
        guard let approvalCalls = YourAccountSwap.approvalCalls(approvals) else {
            throw Failure(message: String(localized: "This swap could not be written"))
        }
        // The approvals in words, once per token for the sum, as they are called.
        var approved: [Words.Approval] = []
        for call in approvalCalls {
            let contract = call.to.lowercased()
            let token = sold.first { $0.token.contract?.lowercased() == contract }?.token
                // A dollar a swap bought first, crossing.
                ?? (contract == net.dollar.lowercased() ? YourAccountOp.dollar(on: net) : nil)
            let units = SafeCalldata.decimal(Array(call.data.suffix(32)))
            // The spender is the router, named by its exchange, or Across's
            // SpokePool.
            let spenderAddress = SafeABI.hex(Array(call.data[16..<36]))
            let spender = YourAccountSwap.exchange(ofRouter: spenderAddress)
                ?? (YourAccountAcross.isSpoke(spenderAddress) ? "Across" : YourAccount.short(spenderAddress))
            approved.append(Words.Approval(figure: token.map { figure(units, $0) } ?? units,
                                           symbol: token?.symbol ?? Words.short(call.to), spender: spender))
        }
        var calls = approvalCalls + steps.flatMap(\.calls)
        var words = approved.map { Words.approve($0.figure, $0.symbol, to: $0.spender) } + stepWords
        // The simulation is run beside everything below (whether
        // the account is on the network, its key): it waits on none of them.
        let simulatedSteps = steps, simulatedSymbols = symbols
        async let simulating = check(net, account: account, approvals: approvalCalls, steps: simulatedSteps, symbols: simulatedSymbols)
        // Kept once on: an account never leaves a network, and
        // "not on it" is always asked again.
        let deployed = try await knownDeployed(net, account)
        // The keys chosen at Create: with the operation that
        // opens the account on this network, after everything it sends.
        var tail = ""
        if !deployed { words.append(Words.opens(network: net.name)) }
        if !deployed, let setup = try await setupCalls(net, account) {
            calls += setup
            tail = " · " + String(localized: "and your keys")
            if YourAccountRecovery.publicKey(for: account) != nil { words.append(Words.addsRecovery) }
            if YourAccountSetup.choice(for: account)?.signer != nil { words.append(Words.addsSigner) }
            report("setup: \(setup.count) calls")
        }
        let (signerIndex, signer) = try await deviceSigner(net, account, deployed: deployed)
        let next = try YourAccountKey.nextKey(after: signerIndex)
        guard let nextKey = YourAccountKey.publicKey(next) else {
            throw Failure(message: String(localized: "This send could not be written"))
        }
        words.append(Words.rotate(to: next))
        let simulated = await simulating
        if let arriving {
            arrives = await arriving.value
            report("across: arrives=\(arrives.map { String($0) } ?? "-")")
        }
        let assembled = Assembled(items: items, net: net, account: account, calls: calls, words: words,
                                  payments: payments, approvals: approved, sold: sold, steps: steps, simulated: simulated,
                                  deployed: deployed, reasonTail: tail,
                                  signerIndex: signerIndex, next: next, nextKey: nextKey, signer: signer,
                                  roundUpWaits: roundUpWaits, crossing: crossing, arrives: arrives)
        return AssembledParts(assembled: assembled, approvalCount: approvalCalls.count, symbols: symbols)
    }

    // MARK: - Revoke

    /// Take back what the account let others spend: every revoke on one
    /// network in one operation, signed by this iPhone, with the key change.
    /// The calls are `WalletPrepare`'s own (`revokeTo`/`revokeData`), the
    /// same bytes the prepare card has always shown.
    static func revoke(_ revokes: [(to: String, data: String)], on net: Network, reason: String,
                       stage: @escaping @Sendable (Stage) async -> Void) async throws -> Sent {
        guard let account = YourAccountKey.address else {
            throw Failure(message: String(localized: "There is no account on this iPhone"))
        }
        guard let zero = SafeABI.word(uint256: "0") else { throw Failure(message: String(localized: "This send could not be written")) }
        var calls: [YourAccountOp.Call] = []
        for r in revokes {
            guard SafeABI.word(address: r.to) != nil, let data = SafeABI.hexBytes(r.data) else {
                throw Failure(message: String(localized: "This send could not be written"))
            }
            calls.append(.init(operation: 0, to: r.to, value: zero, data: data))
        }
        guard !calls.isEmpty else { throw Failure(message: String(localized: "Nothing to revoke")) }
        await stage(.preparing)
        let deployed = try await isDeployed(net, account)
        let (signerIndex, device) = try await deviceSigner(net, account, deployed: deployed)
        let next = try YourAccountKey.nextKey(after: signerIndex)
        guard let nextKey = YourAccountKey.publicKey(next) else {
            throw Failure(message: String(localized: "This send could not be written"))
        }
        let outcome = try await operate(net, account: account, deployed: deployed, calls: calls,
                                        rotateTo: nextKey, payments: [], signer: device,
                                        reason: reason, stage: stage)
        return Sent(outcome: await settle(outcome, net, account, next: next, x: nextKey.x), network: net)
    }

    // MARK: - Private money's contract calls

    /// **YOUR ACCOUNT SENDS PRIVATE MONEY'S CALLS ON ETHEREUM.** The keystore
    /// registration (the account is the owner of its private account), a
    /// yield deposit (a token's approval, then the router), or Take it back
    /// (the ragequit, which the pool lets only the owner send, then the zap
    /// that turns the shares back into the token): each list in ONE
    /// operation, signed with Face ID, the key change with it. Before Face
    /// ID the calls run against the real state as the account
    /// (`eth_simulateV1`, as `check` runs every send) and nothing is signed
    /// unless every call succeeds — a node that will not simulate signs
    /// nothing either. `value` is decimal wei.
    /// `spending` is the tokens the calls take from the account, so a fee
    /// paid in the same USDC is held to what is left beside them.
    static func privateCalls(_ list: [(to: String, data: String, value: String)], on net: Network, reason: String,
                             spending: [YourAccountOp.Payment] = [],
                             coSigner: CoSigner? = nil,
                             stage: @escaping @Sendable (Stage) async -> Void) async throws -> Sent {
        guard let account = YourAccountKey.address else {
            throw Failure(message: String(localized: "There is no account on this iPhone"))
        }
        var calls: [YourAccountOp.Call] = []
        for c in list {
            guard SafeABI.word(address: c.to) != nil, let data = SafeABI.hexBytes(c.data),
                  let value = SafeABI.word(uint256: c.value) else {
                throw Failure(message: String(localized: "This send could not be written"))
            }
            calls.append(.init(operation: 0, to: c.to, value: value, data: data))
        }
        guard !calls.isEmpty else { throw Failure(message: String(localized: "This send could not be written")) }
        await stage(.preparing)
        #if DEBUG && targetEnvironment(simulator)
        // A rehearsed deposit has no proof a contract would take: not sent.
        if MoneyRehearsal.isOn { return Sent(outcome: .landed(transaction: "0x" + String(repeating: "5a", count: 32), rotated: false), network: net) }
        #endif
        // The simulation, the deployed check and the signer lookup need no
        // other's answer: asked at once, as Swap's `assemble` asks them. A
        // failed simulation still signs nothing; it is held to before Face ID.
        let simulatedCalls = calls
        async let simulating = check(net, account: account, approvals: [], steps: [(calls: simulatedCalls, swap: nil)])
        let deployed = try await knownDeployed(net, account)
        let (signerIndex, device) = try await deviceSigner(net, account, deployed: deployed)
        let simulated = await simulating
        if case .notChecked = simulated.checked {
            throw Failure(message: String(localized: "\(net.name) could not check this, so nothing was signed"))
        }
        try require(simulated, on: net, swaps: false)
        let next = try YourAccountKey.nextKey(after: signerIndex)
        guard let nextKey = YourAccountKey.publicKey(next) else {
            throw Failure(message: String(localized: "This send could not be written"))
        }
        let outcome = try await operate(net, account: account, deployed: deployed, calls: calls,
                                        rotateTo: nextKey, payments: spending, signer: device, coSigner: coSigner,
                                        reason: reason, stage: stage)
        return Sent(outcome: await settle(outcome, net, account, next: next, x: nextKey.x), network: net)
    }

    /// **LEND'S CALLS TAKE THE SAME PATH:** run against the real
    /// state as the account, then one Face ID operation; a call that fails,
    /// or a node that will not simulate, signs nothing. `AaveLend.checked`
    /// has already held every call to the market's asset and Pool.
    static func lendCalls(_ list: [(to: String, data: String, value: String)], on net: Network, reason: String,
                          stage: @escaping @Sendable (Stage) async -> Void) async throws -> Sent {
        try await privateCalls(list, on: net, reason: reason, stage: stage)
    }

    /// **AN APP'S TRANSACTION TAKES THE SAME PATH:** a call an
    /// app in Apps on Aztec's browser asked for, after its sheet said what it
    /// does. Run against the real state as the account, then Face ID; a call
    /// that fails, or a node that will not simulate, signs nothing. An
    /// account that needs both keys (threshold 2, the spend limit's) asks
    /// its Signer too, as every swap does; one with no Signer sends nothing.
    static func appCalls(_ list: [(to: String, data: String, value: String)], on net: Network, reason: String,
                         signer: @escaping @MainActor (String) -> CoSigner,
                         stage: @escaping @Sendable (Stage) async -> Void) async throws -> Sent {
        guard let account = YourAccountKey.address else {
            throw Failure(message: String(localized: "There is no account on this iPhone"))
        }
        var coSigner: CoSigner?
        if try await knownDeployed(net, account), try await knownThreshold(net, account) >= 2 {
            guard let owner = try await knownSigners(net, account).first else {
                throw Failure(message: String(localized: "Add a signer first: this account sends with both keys"))
            }
            coSigner = await signer(owner)
        }
        return try await privateCalls(list, on: net, reason: reason, coSigner: coSigner, stage: stage)
    }

    // MARK: - One operation, end to end

    /// Build, price, check, hash, sign, verify, send and follow one
    /// operation. Shared by a send, adding the recovery key and recovery.
    private static func operate(_ net: Network, account: String, deployed: Bool, calls: [YourAccountOp.Call],
                                rotateTo next: (x: [UInt8], y: [UInt8])?, payments: [YourAccountOp.Payment],
                                signer: Signer, coSigner: CoSigner? = nil, about: SignerAbout? = nil, alsoSigner: Signer? = nil,
                                reason: String, dryRun: Bool = false,
                                pinned: YourAccountOp.Op? = nil,
                                pinnedAnswer: (entry: YourAccountOp.Entry, bytes: [UInt8])? = nil,
                                beforeSigning: @escaping @Sendable () async throws -> Void = {},
                                usdcIn: String = "0", tokensIn: [String: String] = [:],
                                report: @escaping @Sendable (String) -> Void = { _ in },
                                stage: @escaping @Sendable (Stage) async -> Void) async throws -> Sent.Outcome {
        // **EVERY READ BEFORE FACE ID AT ONCE (user: "it should be
        // seamless and lightning fast").** Each is a round trip of a second
        // or more over Tor, and they were asked one after another: the
        // account's contract, its threshold, its nonce, the ETH and the fee
        // deposit, every token sent. None needs another's answer.
        var out: [String: String] = [:]
        for p in payments { out[p.token.contract ?? "", default: "0"] = YourAccountOp.sum(out[p.token.contract ?? "", default: "0"], p.amount) }
        let tokens = dryRun ? [] : payments.map(\.token).filter { $0.contract != nil }.reduce(into: [YourAccountOp.Token]()) { kept, token in
            if !kept.contains(where: { $0.contract!.lowercased() == token.contract!.lowercased() }) { kept.append(token) }
        }
        // A second passkey of this iPhone's or the Signer, never both.
        guard coSigner == nil || alsoSigner == nil else {
            throw Failure(message: String(localized: "This send could not be written"))
        }
        let given = coSigner
        // The account's contract and threshold as kept.
        func entryNow() async throws -> YourAccountOp.Entry { deployed ? try await knownEntry(net, account) : .module4337 }
        func needsSigner() async throws -> Bool { given == nil && alsoSigner == nil && deployed ? try await knownThreshold(net, account) >= 2 : false }
        func nonceNow() async throws -> UInt64? { deployed ? try await nonce(net, account) : nil }
        func depositNow() async -> String { deployed ? await feeDeposit(net, of: account) : "0" }
        func tokensNow() async -> [String: String?] {
            await withTaskGroup(of: (String, String?).self) { group in
                for token in tokens { group.addTask { (token.contract!, await balance(net, token, of: account)) } }
                var held: [String: String?] = [:]
                for await (contract, units) in group { held[contract] = units }
                return held
            }
        }
        async let entryRead = entryNow()
        async let bothRead = needsSigner()
        async let nonceRead = nonceNow()
        async let ethRead = balance(net, YourAccountOp.eth, of: account)
        async let depositRead = depositNow()
        async let tokenRead = tokensNow()
        // The fee, beside the nonce and the rest: nothing pinned means
        // `build` would ask it after them. One that fails is asked again there.
        async let feeRead: (maxFee: UInt64, tip: UInt64)? = pinned == nil ? try? gasPrice(on: net) : nil
        // Which contract this account answers through on this network:
        // the 4337 module, or the 7579 adapter.
        let entry = try await entryRead
        // **BOTH KEYS MEAN BOTH KEYS, FOR EVERYTHING.** With the
        // co-signer required, every operation the owners sign — a recovery key
        // set up, a Signer added, an approval revoked, recovery itself — needs
        // the Signer as well; one that came without it is given it here,
        // whichever contract the account answers through.
        var coSigner = coSigner
        if coSigner == nil, deployed, try await bothRead {
            guard let asked = await defaultCoSigner(net, account) else {
                throw Failure(message: String(localized: "Your co-signer signs this too, and none is on \(net.name)"))
            }
            coSigner = asked
        }
        let knownNonce = try await nonceRead
        var op = try await build(net, account: account, deployed: deployed, entry: entry, calls: calls, rotateTo: next,
                                 signerOwner: signer.owner, coSignerOwner: coSigner?.owner,
                                 alsoSignerOwner: alsoSigner?.owner, pinned: pinned,
                                 knownNonce: knownNonce, knownFee: await feeRead, report: report)
        guard var maxCost = op.maxCost else {
            throw Failure(message: String(localized: "\(net.name) could not price this send"))
        }

        // Enough ETH for everything it sends and the most the fee can be, or
        // the fee from the account's USDC where the network has
        // Circle's paymaster, or Pimlico's, and ETH is short for the
        // fee alone. The ETH a
        // send moves is never fronted.
        guard let onHand = await ethRead else {
            throw Failure.noAnswer(String(localized: "\(net.name) did not answer"))
        }
        let held = YourAccountOp.sum(onHand, await depositRead)
        let ethOut = out[""] ?? "0"
        // A preview's operation was fitted when it was priced; one built
        // here is fitted now, before the rule below reads its fee.
        if pinned == nil {
            let fit = await fitted(op, on: net, ethOut: ethOut, held: held)
            if fit != op, let cost = fit.maxCost { op = fit; maxCost = cost; report("fee fitted to the bundler's floor") }
        }
        // **A CEILING NO BUNDLER CAN RAISE (security review 2026-12-18).**
        // The bundler prices the gas and the fee after Face ID; a lying one
        // could take the balance as "fee". No ordinary operation comes near
        // this, so one past it is refused, not paid.
        guard maxCost <= feeCeiling(net) else {
            report("fee \(maxCost) over the ceiling \(feeCeiling(net))")
            throw Failure(message: String(localized: "\(net.name)'s fee is far above normal. Nothing sent. Try later."))
        }
        report("held=\(held) fee<=\(maxCost)")
        var usdcFee: String?
        if !YourAccountOp.atMost(YourAccountOp.sum(ethOut, String(maxCost)), held) {
            let dollar = YourAccountOp.dollar(on: net).contract?.lowercased()
            let usdcOut = out.first { $0.key.lowercased() == dollar }?.value ?? "0"
            var feeOnly = YourAccountOp.atMost(ethOut, held)
            #if DEBUG
            // The dry run's 1 wei to itself stands for a send of no ETH.
            if dryRun, pretendsUSDC { feeOnly = true }
            #endif
            if feeOnly, alsoSigner == nil,
               let paid = try await payInUSDC(net, account: account, deployed: deployed, entry: entry, calls: calls, rotateTo: next,
                                              signer: signer, coSignerOwner: coSigner?.owner, knownNonce: knownNonce,
                                              usdcOut: usdcOut, usdcIn: usdcIn, report: report, stage: stage),
               let again = paid.op.maxCost {
                // The USDC operation's gas, held under the same ceiling, with
                // the last step Pimlico charges for by the terms it signed,
                // read from the operation's own bytes.
                let charge = YourAccountGas.pimlicoTerms(paid.op.paymasterData)?.postOpGas ?? 0
                guard let most = paid.op.maxCost(charging: charge), most <= feeCeiling(net) else {
                    report("USDC fee \(again) and \(charge) gas over the ceiling \(feeCeiling(net))")
                    throw Failure(message: String(localized: "\(net.name)'s fee is far above normal. Nothing sent. Try later."))
                }
                op = paid.op
                maxCost = again
                usdcFee = paid.cost
            } else {
                let ethNeed = YourAccountOp.sum(ethOut, String(maxCost))
                let need = YourAccountOp.spoken(ethNeed, decimals: 18)
                guard dryRun else { throw Failure(message: shortOfETH(need: ethNeed, held: held, on: net, deployed: deployed)) }
                report("short: needs \(need) ETH with the fee")
            }
        }

        // What the person approves is computed HERE, and the module must
        // agree: a node's word alone never chooses the bytes this phone signs.
        // Asked now, beside the balances still on their way.
        let hash = YourAccountOp.safeOpHash(op, chainId: net.chainId)
        let opNow = op
        // **ASKED WITH THE PREVIEW, WHEN IT IS THIS OPERATION.**
        // The same bytes to the same contract give the same answer: one the
        // preview asked for its own operation stands for this one only when
        // the two hash alike (nonce, gas and calls included) through the
        // same entry; anything else is asked now.
        let asked = pinnedAnswer.flatMap { kept -> [UInt8]? in
            guard let pinned, kept.entry == entry,
                  YourAccountOp.safeOpHash(pinned, chainId: net.chainId) == hash else { return nil }
            return kept.bytes
        }
        if asked != nil { report("the module's answer: asked with the preview") }
        func theirsNow() async throws -> [UInt8]? {
            if let asked { return asked }
            return try await moduleAnswer(net, entry: entry, op: opNow)
        }
        async let theirsRead = theirsNow()

        // Enough of each token for everything it sends (the fee's USDC, where
        // it is paid that way, was held to above).
        let fee = String(maxCost)
        // Every token the transaction moves, whatever list it came from
        // (the sentence sends and swaps any token you hold).
        let tokensHeld = await tokenRead
        for token in tokens {
            guard let total = out[token.contract!] else { continue }
            // A swap before the send brings its minimum: the simulation has
            // run them in order already.
            let coming = tokensIn[token.contract!.lowercased()] ?? "0"
            guard let tokenHeld = tokensHeld[token.contract!] ?? nil,
                  YourAccountOp.atMost(total, YourAccountOp.sum(tokenHeld, coming)) else {
                throw Failure(message: String(localized: "Not enough \(token.symbol) on \(net.name)"))
            }
        }

        // The adapter's `getSafeOp` zeroes the signature, so its
        // `operationData` is the one the Signer's check needs too.
        let answer = try await theirsRead
        let operationData = entry == .adapter ? answer : YourAccountOp.safeOpData(op, chainId: net.chainId)
        let theirs = entry == .adapter ? answer.map(Keccak256.hash) : answer
        guard theirs == hash, let digest = SafeWebAuthn.signingDigest(challenge: hash) else {
            throw Failure(message: String(localized: "Safe's module and this iPhone disagree. Nothing signed."))
        }
        // The caller's own gate (a kept preview's recheck), already asked.
        try await beforeSigning()

        await stage(.signing)
        let feeText = YourAccountOp.spoken(fee, decimals: 18)
        let feeWords = usdcFee.map { String(localized: "fee up to $\(YourAccountGas.spoken($0)) from your USDC") }
            ?? String(localized: "fee up to \(feeText) ETH")
        let (r, s) = try await signer.sign(digest, reason + " · " + feeWords)
        // The exact bytes, checked by Safe's passkey factory before they go:
        // asked while the Signer is, and answered before anything is sent.
        guard let assertion = SafeWebAuthn.signatureBytes(r: r, s: s),
              let check = SafeWebAuthn.isValidSignatureForSignerCalldata(message: hash, signature: assertion, x: signer.x, y: signer.y),
              let checkBytes = SafeABI.hexBytes(check),
              let signature = YourAccountOp.signature(r: r, s: s, owner: signer.owner) else {
            throw Failure(message: String(localized: "The signature did not check out, so nothing was sent"))
        }
        let factoryCheck = Task { (try? await ethCall(net, to: SafeWebAuthn.factory, data: checkBytes)).map(SafeWebAuthn.isMagic) }
        func passkeyChecks() async throws {
            switch await factoryCheck.value {
            case true?: break
            case false?: throw Failure(message: String(localized: "The signature did not check out, so nothing was sent"))
            case nil: throw Failure(message: String(localized: "\(net.name) did not answer, so nothing was sent"))
            }
            report("signed: the passkey factory verifies it")
        }
        op.signature = signature
        if let alsoSigner {
            // This iPhone's other key, over the same digest,
            // checked by the factory like the first; then the Safe is asked
            // whether the two together are its signatures.
            await stage(.signing)
            let second: (r: [UInt8], s: [UInt8])
            do { second = try await alsoSigner.sign(digest, reason) } catch { factoryCheck.cancel(); throw error }
            guard let assertion2 = SafeWebAuthn.signatureBytes(r: second.r, s: second.s),
                  let check2 = SafeWebAuthn.isValidSignatureForSignerCalldata(message: hash, signature: assertion2,
                                                                              x: alsoSigner.x, y: alsoSigner.y),
                  let check2Bytes = SafeABI.hexBytes(check2),
                  let both = YourAccountOp.twoPasskeySignatures((signer.owner, r, s), (alsoSigner.owner, second.r, second.s)) else {
                factoryCheck.cancel()
                throw Failure(message: String(localized: "The signature did not check out, so nothing was sent"))
            }
            try await passkeyChecks()
            switch (try? await ethCall(net, to: SafeWebAuthn.factory, data: check2Bytes)).map(SafeWebAuthn.isMagic) {
            case true?: break
            case false?: throw Failure(message: String(localized: "The signature did not check out, so nothing was sent"))
            case nil: throw Failure(message: String(localized: "\(net.name) did not answer, so nothing was sent"))
            }
            // On the adapter the Safe itself answers for the pair; on the 4337
            // module the bundler's validation does, before anything lands.
            if entry == .adapter {
                guard let operationData else {
                    throw Failure(message: String(localized: "The signature did not check out, so nothing was sent"))
                }
                let check = YourAccount.sel("checkSignatures(bytes32,bytes,bytes)") + hash + YourAccount.w(96)
                    + YourAccount.w(96 + YourAccount.dynamic(operationData).count)
                    + YourAccount.dynamic(operationData) + YourAccount.dynamic(Array(both.dropFirst(12)))
                do {
                    _ = try await ethCall(net, to: account, data: check)
                } catch {
                    throw Failure(message: String(localized: "The signature did not check out, so nothing was sent"))
                }
            }
            op.signature = both
            report("both passkeys: the account takes them")
        } else if let coSigner {
            // The second key, over the same hash; then the Safe itself is
            // asked whether the two together are its signatures.
            guard let typedData = YourAccountOp.safeOpTypedData(op, chainId: net.chainId) else {
                factoryCheck.cancel()
                throw Failure(message: String(localized: "This send could not be written"))
            }
            await stage(.cosigning)
            let ecdsa: [UInt8]
            do {
                ecdsa = try await SignerAbout.$now.withValue(about ?? SignerAbout(words: reason)) {
                    try await SignerAbout.$keySigned.withValue(true) { try await coSigner.sign(hash, typedData) }
                }
            } catch { factoryCheck.cancel(); throw error }
            try await passkeyChecks()
            guard let both = YourAccountOp.bothSignatures(r: r, s: s, owner: signer.owner, signer: coSigner.owner, ecdsa: ecdsa) else {
                throw Failure(message: String(localized: "The signature did not check out, so nothing was sent"))
            }
            guard let operationData else {
                throw Failure(message: String(localized: "The signature did not check out, so nothing was sent"))
            }
            let check = YourAccount.sel("checkSignatures(bytes32,bytes,bytes)") + hash + YourAccount.w(96)
                + YourAccount.w(96 + YourAccount.dynamic(operationData).count)
                + YourAccount.dynamic(operationData) + YourAccount.dynamic(Array(both.dropFirst(12)))
            do {
                _ = try await ethCall(net, to: account, data: check)
            } catch {
                throw Failure(message: String(localized: "The signature did not check out, so nothing was sent"))
            }
            op.signature = both
            report("cosigned: the account takes both signatures")
        } else {
            try await passkeyChecks()
        }
        if dryRun { return .dryRun }
        return try await submit(op, net, account: account, stage: stage)
    }

    /// What the account's module says of `op`: its operation hash (the 4337
    /// module), or `getSafeOp`'s `operationData` (the adapter), which the
    /// phone hashes itself. The signature is no part of either.
    static func moduleAnswer(_ net: Network, entry: YourAccountOp.Entry, op: YourAccountOp.Op) async throws -> [UInt8]? {
        switch entry {
        case .module4337:
            return SafeABI.hexBytes(try await ethCall(net, to: YourAccount.module4337, data: YourAccountOp.operationHashCall(op)))
        case .adapter:
            return SafeABI.hexBytes(try await ethCall(net, to: YourAccount7579.adapter, data: YourAccountOp.safeOpCall(op)))
                .flatMap(YourAccountOp.firstBytes)
        }
    }

    /// The operation `operate` signs, built and priced but unsigned: its
    /// callData with the key change, its nonce (or its creation), a dummy
    /// signature of the right shape, the bundler's estimate. The preview
    /// prices exactly this.
    static func build(_ net: Network, account: String, deployed: Bool, entry: YourAccountOp.Entry,
                      calls: [YourAccountOp.Call], rotateTo next: (x: [UInt8], y: [UInt8])?,
                      signerOwner: String, coSignerOwner: String?, alsoSignerOwner: String? = nil,
                      pinned: YourAccountOp.Op? = nil,
                      knownNonce: UInt64? = nil,
                      knownFee: (maxFee: UInt64, tip: UInt64)? = nil,
                      gas: UsdcGas? = nil,
                      report: @escaping @Sendable (String) -> Void = { _ in }) async throws -> YourAccountOp.Op {
        // A token approved to Multicall3 would ride every spend limit's ETH
        // route: never, from any operation.
        guard !calls.contains(where: YourAccount7579.approvesMulticall3) else {
            throw Failure(message: String(localized: "This send could not be written"))
        }
        guard let callData = YourAccountOp.callData(calls: calls, rotateTo: next, entry: entry) else {
            throw Failure(message: String(localized: "This send could not be written"))
        }
        var op = YourAccountOp.Op(sender: account, nonce: 0, factory: nil, factoryData: [], callData: callData)
        op.entry = entry
        // With nothing pinned the fee is asked for whatever the nonce is, so
        // the two are asked at once; a pinned operation may need no fee.
        var fee = knownFee
        if deployed, knownNonce == nil, pinned == nil, fee == nil {
            async let feeAsked = gasPrice(on: net)
            op.nonce = try await nonce(net, account)
            fee = try await feeAsked
        } else if deployed {
            if let knownNonce { op.nonce = knownNonce } else { op.nonce = try await nonce(net, account) }
        } else {
            guard let origin = YourAccountKey.origin else {
                throw Failure(message: String(localized: "This send could not be written"))
            }
            op.factory = YourAccount.proxyFactory
            op.factoryData = YourAccountOp.factoryData(x: origin.x, y: origin.y)
        }
        if let alsoSignerOwner {
            let r = [UInt8](repeating: 0x11, count: 32), s = [UInt8](repeating: 0x22, count: 32)
            guard let dummy = YourAccountOp.twoPasskeySignatures((signerOwner, r, s), (alsoSignerOwner, r, s)) else {
                throw Failure(message: String(localized: "This send could not be written"))
            }
            op.signature = dummy
        } else if let coSignerOwner {
            guard let dummy = YourAccountOp.bothSignatures(r: [UInt8](repeating: 0x11, count: 32), s: [UInt8](repeating: 0x22, count: 32),
                                                           owner: signerOwner, signer: coSignerOwner,
                                                           ecdsa: [UInt8](repeating: 0x11, count: 64) + [27]) else {
                throw Failure(message: String(localized: "This send could not be written"))
            }
            op.signature = dummy
        } else {
            op.signature = YourAccountOp.dummySignature(owner: signerOwner)
        }
        // Gas in USDC: the paymaster and what it is handed are
        // part of what is priced and signed. The two limits here only let
        // the estimate run its steps; the estimate's own replace them.
        if let gas {
            op.paymaster = gas.paymaster
            op.paymasterData = gas.data
            op.paymasterVerificationGasLimit = 500_000
            op.paymasterPostOpGasLimit = gas.postOpFloor
        }
        // A preview's own gas and fee, when its operation is this one byte
        // for byte: what Details showed, hash included, is what is signed.
        if let pinned, pinned.sender == op.sender, pinned.nonce == op.nonce, pinned.nonceKey == op.nonceKey,
           pinned.factory == op.factory, pinned.factoryData == op.factoryData, pinned.callData == op.callData,
           pinned.entry == op.entry, pinned.signature.count == op.signature.count,
           pinned.paymaster == op.paymaster, pinned.paymasterData == op.paymasterData {
            op.paymasterVerificationGasLimit = pinned.paymasterVerificationGasLimit
            op.paymasterPostOpGasLimit = pinned.paymasterPostOpGasLimit
            op.verificationGasLimit = pinned.verificationGasLimit
            op.callGasLimit = pinned.callGasLimit
            op.preVerificationGas = pinned.preVerificationGas
            op.maxFeePerGas = pinned.maxFeePerGas
            op.maxPriorityFeePerGas = pinned.maxPriorityFeePerGas
            report("pinned: the preview's gas and fee")
            return op
        }
        let priced = if let fee { fee } else { try await gasPrice(on: net) }
        op.maxFeePerGas = priced.maxFee
        op.maxPriorityFeePerGas = priced.tip
        // A balance override lets the bundler estimate whatever the account
        // holds, so a short balance is said below in words. A million ETH:
        // the balance it is told replaces the real one, so anything a send
        // could move must fit in it.
        var override: [String: Any] = [account: ["balance": "0xd3c21bcecceda1000000"]]
        // Priced as if the paymaster's allowance stood, where the permit
        // that gives it is not signed yet. The estimate's alone.
        if let gas {
            var slots: [String: String] = [:]
            if gas.assumeAllowance {
                slots[YourAccountGas.allowanceSlot(owner: account, spender: gas.paymaster)] = "0x" + String(repeating: "f", count: 64)
            }
            #if DEBUG
            if pretendsUSDC { slots[YourAccountGas.balanceSlot(owner: account)] = "0x" + String(repeating: "0", count: 56) + "3b9aca00" }
            #endif
            if !slots.isEmpty { override[gas.token] = ["stateDiff": slots] }
        }
        let estimate = try await bundler(net, "eth_estimateUserOperationGas", [op.json, YourAccount.entryPoint, override]) as? [String: Any] ?? [:]
        // The dummy fails verification, so verification gas is the fallback
        // path's — an over-estimate, never short; a tenth more on each. A
        // number that overflows is a refusal, never a trap.
        func q(_ k: String) -> UInt64? {
            guard let v = (estimate[k] as? String).flatMap({ UInt64($0.dropFirst(2), radix: 16) }) else { return nil }
            let (m, overflow) = v.multipliedReportingOverflow(by: 11)
            return overflow ? nil : m / 10
        }
        guard let vgl = q("verificationGasLimit"), let cgl = q("callGasLimit"), let pvg = q("preVerificationGas"),
              vgl > 0, cgl > 0 else {
            throw Failure(message: String(localized: "\(net.name) could not price this send"))
        }
        // With both keys the dummy's ECDSA half fails first, so the estimate
        // never reaches the passkey's P-256 check the real pair pays for
        // (AA26 on Base): that check, and more, on top.
        // Two passkeys the same: the Safe stops at the first.
        report("gas verification=\(vgl) call=\(cgl) pre=\(pvg)")
        op.verificationGasLimit = coSignerOwner == nil && alsoSignerOwner == nil ? vgl : vgl + 100_000
        op.callGasLimit = cgl
        op.preVerificationGas = pvg
        if let gas {
            // The paymaster's two steps, as the bundler measured them and a
            // tenth more. Where the allowance was assumed the permit did not
            // run: USDC's `permit` and the account's own check of its
            // signature are gas the real operation pays, so that estimate is
            // for a fee line and never signed with a permit in it
            // (`payInUSDC` prices again with the permit it carries).
            op.paymasterVerificationGasLimit = max(q("paymasterVerificationGasLimit") ?? 0, 150_000)
            op.paymasterPostOpGasLimit = max(q("paymasterPostOpGasLimit") ?? 0, gas.postOpFloor)
            report("gas paymaster verification=\(op.paymasterVerificationGasLimit) postOp=\(op.paymasterPostOpGasLimit)")
        }
        return op
    }

    // MARK: - Following an operation past `.pending` (the review of 2026-10-26)

    /// The operation `submit` sent in this task: its own id (the user
    /// operation's hash) and its nonce, so a caller can tell later whether a
    /// `.pending` operation landed, failed or still may land. Set through
    /// `$following.withValue(Followed()) { … }`.
    final class Followed: @unchecked Sendable {
        var id: String?
        var nonceKey: [UInt8] = []
        var nonce: UInt64 = 0
    }
    @TaskLocal static var following: Followed?

    /// What the chain says of a followed operation now: the bundler's
    /// receipt (`success`, its transaction), else whether the account's
    /// nonce for its key has passed it (some operation took that nonce).
    /// Nil fields: not answered.
    struct Followup: Equatable, Sendable {
        var receipt: Bool?
        var tx: String?
        var nonceMoved: Bool?
    }

    /// The bundler's receipt for an operation, on the account's own circuit.
    private static func receiptOf(_ net: Network, id: String, account: String) async -> [String: Any]? {
        let circuit: String? = account.lowercased()
        return await IngestSupport.$torIsolation.withValue(circuit) { () async -> [String: Any]? in
            (try? await bundler(net, "eth_getUserOperationReceipt", [id])) as? [String: Any]
        }
    }

    static func followup(id: String, nonceKey: [UInt8], nonce: UInt64, account: String, on net: Network) async -> Followup {
        if let receipt = await receiptOf(net, id: id, account: account) {
            let tx = (receipt["receipt"] as? [String: Any])?["transactionHash"] as? String
            return Followup(receipt: (receipt["success"] as? Bool) == true, tx: tx, nonceMoved: true)
        }
        guard let now = try? await self.nonce(net, account, key: nonceKey) else { return Followup() }
        return Followup(nonceMoved: now > nonce)
    }

    /// Sends a signed operation and follows it to the chain.
    private static func submit(_ op: YourAccountOp.Op, _ net: Network, account: String,
                               stage: @escaping @Sendable (Stage) async -> Void) async throws -> Sent.Outcome {
        // Followed by its OWN id, known before it goes, so a late or lost
        // answer from the bundler can still be traced to whether it landed.
        let id = SafeABI.hex(YourAccountOp.userOpHash(op, chainId: net.chainId))
        // A caller that must follow the operation past `.pending` (private
        // money's deposits and round-ups, the review of 2026-10-26) keeps it.
        if let followed = following {
            followed.id = id
            followed.nonceKey = op.nonceKey
            followed.nonce = op.nonce
        }
        await stage(.sending)
        // What the account is may change with this operation:
        // forgotten now, and again once it settles.
        await forgetFacts(net, account)
        await YourAccountTokens.forgetShared()
        defer { Task { await forgetFacts(net, account); await YourAccountTokens.forgetShared() } }
        var refusal: String?
        do {
            _ = try await bundler(net, "eth_sendUserOperation", [op.json, YourAccount.entryPoint])
        } catch let failure as Failure {
            // The operation itself is invalid (prefund, signature, a revert in
            // validation): it can land nowhere, so the refusal is final now.
            // Anything else — a nonce already used, an outage — is followed.
            // Read from the bundler's own text: the words said to a person
            // carry no code. Not final if one asked earlier never answered.
            if let raw = failure.raw, !failure.silent, PublicPendingRule.isFinal(raw) { throw failure }
            // No bundler answering in time is not a refusal: one
            // may have taken it late, so it is followed the full two minutes.
            if failure.raw != nil { refusal = failure.message }
            // **A REFUSAL THAT SAYS IT IS ALREADY QUEUED (improve spec
            // 2026-12-10, item 3).** "Already known", a replacement refused,
            // or AA25 (the nonce) can mean this very operation sits in a
            // bundler's queue: followed the full two minutes and, unseen,
            // `.pending` like any other, never thrown as nothing sent.
            if let r = failure.raw, PublicPendingRule.mayBeQueued(r) { refusal = nil }
        }
        await stage(.landing)
        func landed() async -> Bool { ((try? await nonce(net, account, key: op.nonceKey)) ?? op.nonce) > op.nonce }
        // **ASKED EVERY SECOND, BY THE CLOCK.** Base makes a block
        // every two seconds; the receipt was first asked two seconds after the
        // send and then every two seconds plus the round trip. Two minutes in
        // all, as before, and a refusal stands after thirty seconds.
        let start = Date()
        var tick = 0
        while Date().timeIntervalSince(start) < 120 {
            try await Task.sleep(for: .seconds(1))
            tick += 1
            if let receipt = await receiptOf(net, id: id, account: account) {
                let tx = (receipt["receipt"] as? [String: Any])?["transactionHash"] as? String
                guard (receipt["success"] as? Bool) == true else {
                    throw Failure(message: String(localized: "It reached \(net.name) and failed: nothing moved but the fee"))
                }
                return .landed(transaction: tx, rotated: false)
            }
            // A refusal stands only once the chain shows nothing moved: a
            // bundler that took it and answered late is followed by another
            // one refusing the same operation.
            if let refusal, tick.isMultiple(of: 3) {
                // The nonce alone could be a revert or another send: unseen,
                // never landed. `PublicPending` asks on.
                if await landed() { return .pending }
                if Date().timeIntervalSince(start) >= 30 { throw Failure(message: refusal, afterSending: true) }
            }
        }
        return .pending
    }

    /// Whether the shared signer now holds the key made for this send; when
    /// it does, the next send's key is made now (`YourAccountKey.used`).
    private static func rotated(_ net: Network, _ account: String, to next: Int, x: [UInt8]) async -> Bool {
        let moved = (try? await configuredX(net, account)) == x
        if moved { YourAccountKey.used(next) }
        return moved
    }

    private static func price(_ op: inout YourAccountOp.Op, on net: Network) async throws {
        let priced = try await gasPrice(on: net)
        op.maxFeePerGas = priced.maxFee
        op.maxPriorityFeePerGas = priced.tip
    }

    /// The fee: Pimlico's own price where it answers, else the node's.
    /// **THE FEE FITS WHAT IS HELD (user, 2026-12-05: "it took
    /// me several attempts to swap tac to usdc … i would be told i need more
    /// eth").** The account must hold the most an operation's fee can be: its
    /// gas limits at the price it offers. That price is the bundler's "fast",
    /// 1.8 times Ethereum's base fee as measured that day (4.45 gwei over
    /// 2.44), so an account holding enough for the fee it would pay was
    /// refused, and a retry passed only when the price dipped. Short at
    /// "fast", the operation offers the bundler's "slow" instead: the lowest
    /// price it quotes, still well over the base fee, so it lands a block or
    /// two later rather than not at all. Never lower than the bundler's own
    /// quote: below it the bundler refuses an operation already signed.
    static func fitted(_ op: YourAccountOp.Op, on net: Network, ethOut: String, held: String?) async -> YourAccountOp.Op {
        guard let held, let cost = op.maxCost,
              !YourAccountOp.atMost(YourAccountOp.sum(ethOut, String(cost)), held),
              let floor = await floorPrice(on: net), floor.maxFee < op.maxFeePerGas else { return op }
        var fit = op
        fit.maxFeePerGas = floor.maxFee
        fit.maxPriorityFeePerGas = min(floor.tip, floor.maxFee)
        return fit
    }

    /// The bundler's lowest quote ("slow"); nil where it gives none.
    private static func floorPrice(on net: Network) async -> (maxFee: UInt64, tip: UInt64)? {
        guard let price = try? await bundler(net, "pimlico_getUserOperationGasPrice", []) as? [String: Any],
              let slow = price["slow"] as? [String: Any],
              let maxFee = (slow["maxFeePerGas"] as? String).flatMap({ UInt64($0.dropFirst(2), radix: 16) }),
              let tip = (slow["maxPriorityFeePerGas"] as? String).flatMap({ UInt64($0.dropFirst(2), radix: 16) })
        else { return nil }
        return (maxFee, tip)
    }

    /// The node's last gas price per network, read beside the bundler's.
    nonisolated(unsafe) private static var nodePrice: [Int: UInt64] = [:]
    private static let nodePriceLock = NSLock()

    /// The most one operation's fee may be, in wei (security review
    /// 2026-12-18): 0.05 ETH on Ethereum and 0.005 on the rest, or on
    /// Ethereum three million gas at twice the node's last price when that
    /// is more — so a deploying send on a busy day still fits, and a
    /// bundler's inflated gas still does not.
    static func feeCeiling(_ net: Network) -> UInt64 {
        guard net.chainId == 1 else { return 5_000_000_000_000_000 }
        let floor: UInt64 = 50_000_000_000_000_000
        guard let p = nodePriceLock.withLock({ nodePrice[net.chainId] }) else { return floor }
        let (busy, overflow) = p.multipliedReportingOverflow(by: 6_000_000)
        // Never past 0.5 ETH, whatever a node says its price is.
        return overflow ? floor : min(max(floor, busy), 500_000_000_000_000_000)
    }

    static func gasPrice(on net: Network) async throws -> (maxFee: UInt64, tip: UInt64) {
        // The node's price is read BESIDE the bundler's, never after it.
        async let nodeRead = try? rpc(net, "eth_gasPrice", []) as? String
        let quote = try? await bundler(net, "pimlico_getUserOperationGasPrice", []) as? [String: Any]
        let node = (await nodeRead).flatMap { UInt64($0.dropFirst(2), radix: 16) }.flatMap { $0 > 0 ? $0 : nil }
        if let node { nodePriceLock.withLock { nodePrice[net.chainId] = node } }
        if let price = quote,
           let fast = price["fast"] as? [String: Any],
           let maxFee = (fast["maxFeePerGas"] as? String).flatMap({ UInt64($0.dropFirst(2), radix: 16) }),
           let tip = (fast["maxPriorityFeePerGas"] as? String).flatMap({ UInt64($0.dropFirst(2), radix: 16) }) {
            // The bundler's price against the node's: more than five times
            // the network's own is no quote, it is a take (security review
            // 2026-12-18). A node that does not answer leaves the ceiling.
            if let p = node {
                // Five times the node's, or the node's plus 3 gwei on a quiet
                // day, when a fixed tip outweighs a 0.2 gwei base.
                let (bound, overflow) = p.multipliedReportingOverflow(by: 5)
                let (quiet, overflow2) = p.addingReportingOverflow(3_000_000_000)
                guard overflow || overflow2 || maxFee <= max(bound, quiet) else {
                    throw Failure(message: String(localized: "\(net.name)'s fee is far above normal. Nothing sent. Try later."))
                }
            }
            return (maxFee, min(tip, maxFee))
        }
        if let p = node {
            let (doubled, overflow) = p.multipliedReportingOverflow(by: 2)
            guard !overflow else { throw Failure(message: String(localized: "\(net.name) could not price this send")) }
            return (doubled, p)
        }
        guard let gas = try await rpc(net, "eth_gasPrice", []) as? String,
              let p = UInt64(gas.dropFirst(2), radix: 16) else {
            throw Failure(message: String(localized: "\(net.name) could not price this send"))
        }
        let (doubled, overflow) = p.multipliedReportingOverflow(by: 2)
        guard !overflow else { throw Failure(message: String(localized: "\(net.name) could not price this send")) }
        return (doubled, p)
    }
}
