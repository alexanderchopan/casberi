import Foundation
import Observation
#if canImport(HeliosShim)
import HeliosShim
#endif

/// **CHAIN VERIFICATION, IN THE APP (`ChainVerify` holds the rules).** One
/// Helios session at a time, started by the first Ethereum read that needs
/// it and stopped after `ChainVerify.idleStop` without one. It asks your own
/// node (`OwnNodeStore`) for proofs if you gave one, directly, else
/// `ChainVerify.publicExecution` through Tor, and a second when it is slow; and your beacon node directly,
/// else `ChainVerify.publicBeacon` through Tor. Helios is not a URLSession,
/// so it reaches Tor as a SOCKS proxy (`TorClient.proxyURL`) and its hosts are
/// written to `NetworkLedger` here.
///
/// A read Helios could not prove goes to the node as before, and the Nodes
/// page says "Not verified" and why (`ChainVerifyModel`): a beacon host that
/// is down must not take the account's Ethereum away. iOS only: the Mac has
/// no Helios (no Catalyst slice, `Vendor/HeliosKit/Package.swift`) and reads
/// as before.
enum ChainVerifyStore {
    /// The receipts' name for the beacon host (declared in `NetworkReach`);
    /// the proofs are asked of Your account's own node and named with it.
    static let service = "Chain verification"
    private static let checkpointKey = "yourAccount.checkpoint"

    static var available: Bool {
        #if canImport(HeliosShim)
        true
        #else
        false
        #endif
    }

    /// In place of an answer: the node's did not prove (`ChainVerify.isDisproof`),
    /// and the caller refuses the read instead of asking the node.
    struct Disproved {}

    /// The verified answer, `Disproved`, or nil, and then the caller reads the node.
    static func read(_ method: String, _ params: [Any]) async -> Any? {
        guard available, !YourAccountDemo.isOn,
              let paramsJSON = try? JSONSerialization.data(withJSONObject: params),
              let text = String(data: paramsJSON, encoding: .utf8) else { return nil }
        return await withinWait { await ChainVerifySession.shared.read(method, text) }
    }

    /// `ask`'s answer, or nil once `ChainVerify.readWait` has passed: Helios'
    /// request cannot be taken back, so it runs on and only its wait ends.
    static func withinWait(_ wait: TimeInterval = ChainVerify.readWait, pace: Pace = shared,
                           _ ask: @escaping @Sendable () async -> Any?) async -> Any? {
        guard !ChainVerify.isSlow(since: pace.slowSince, now: Date()) else { return nil }
        let began = Date()
        let first = First()
        return await withCheckedContinuation { (c: CheckedContinuation<Any?, Never>) in
            first.waits(c)
            Task {
                let value = await ask()
                if !first.ends(value), value != nil, Date().timeIntervalSince(began) < TimeInterval(ChainVerify.syncWait) {
                    // Late, but the sync it waited on is done: ask it again.
                    pace.slowSince = nil
                }
            }
            Task {
                try? await Task.sleep(for: .seconds(wait))
                guard first.ends(nil) else { return }
                pace.slowSince = Date()
                NSLog("chainVerify| no proof in %.0fs, the node answers", wait)
                ChainVerifyModel.publish(.notVerified(ChainVerify.reason(ChainVerify.tookTooLong)))
            }
        }
    }

    /// When a proof last ran out of time.
    final class Pace: @unchecked Sendable {
        private let lock = NSLock()
        private var at: Date?
        var slowSince: Date? {
            get { lock.withLock { at } }
            set { lock.withLock { at = newValue } }
        }
    }
    static let shared = Pace()

    /// One continuation, resumed by whichever ends first.
    private final class First: @unchecked Sendable {
        private let lock = NSLock()
        private var waiting: CheckedContinuation<Any?, Never>?
        func waits(_ c: CheckedContinuation<Any?, Never>) { lock.withLock { waiting = c } }
        /// False when the other had already ended it.
        func ends(_ value: Any?) -> Bool {
            let c = lock.withLock { let c = waiting; waiting = nil; return c }
            c?.resume(returning: value)
            return c != nil
        }
    }

    // MARK: - The checkpoint

    static var checkpoint: ChainVerify.Checkpoint? {
        UserDefaults.standard.data(forKey: checkpointKey)
            .flatMap { try? JSONDecoder().decode(ChainVerify.Checkpoint.self, from: $0) }
    }

    static func keep(_ c: ChainVerify.Checkpoint) {
        if let data = try? JSONEncoder().encode(c) { DefaultsWrite.set(data, forKey: checkpointKey) }
    }

    /// A finalized root from the beacon host, when no kept one is young
    /// enough: the one answer nothing proves (weak subjectivity), once, and
    /// again only after 13 days unopened. The public host's is used only
    /// where a witness agrees (`ChainVerify.agreed`); your own node's as it is.
    static func fetchCheckpoint(from beacon: String, own: Bool) async -> String? {
        let url = beacon.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/eth/v1/beacon/headers/finalized"
        let json = await IngestSupport.getJSON(url, service: own ? OwnNodeStore.service : nil)
        guard let root = ChainVerify.finalizedRoot(json) else { return nil }
        if own { return root }
        guard let slot = ChainVerify.finalizedSlot(json) else { return nil }
        let said = await withTaskGroup(of: String?.self) { group in
            for host in ChainVerify.checkpointWitnesses {
                group.addTask {
                    ChainVerify.witnessRoot(await IngestSupport.getJSON(host + "/eth/v1/beacon/blocks/\(slot)/root"))
                }
            }
            return await group.reduce(into: [String?]()) { $0.append($1) }
        }
        let ok = ChainVerify.agreed(root, witnesses: said)
        NSLog("chainVerify| checkpoint at slot %d · %d of %d witnesses answered · %@", slot,
              said.compactMap { $0 }.count, said.count, ok ? "agreed" : "refused")
        return ok ? root : nil
    }

    /// Starts the session, or keeps it, with no read to make: Move calls it
    /// while it stands open on Ethereum, so the first sync (5 to 15 s over
    /// Tor) is done before the tap.
    static func warm() async {
        guard available, !YourAccountDemo.isOn else { return }
        _ = await ChainVerifySession.shared.read("eth_blockNumber", "[]")
    }

    // MARK: - Your beacon node

    /// Ask an address the beacon node's two questions. Directly, never
    /// through Tor: the host is yours.
    static func checkBeacon(_ text: String) async -> (verdict: OwnNode.Verdict, url: String?) {
        guard let url = OwnNode.normalized(text) else { return (.notAnAddress, nil) }
        let base = url.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        async let genesis = IngestSupport.getJSON(base + "/eth/v1/beacon/genesis", service: OwnNodeStore.service)
        async let update = IngestSupport.getJSON(base + "/eth/v1/beacon/light_client/finality_update",
                                                 service: OwnNodeStore.service)
        return (ChainVerify.beaconVerdict(genesis: await genesis, update: await update), url)
    }
}

/// What the Nodes page shows under Ethereum.
@MainActor @Observable
final class ChainVerifyModel {
    static let shared = ChainVerifyModel()
    var state: ChainVerify.State = .idle

    nonisolated static func publish(_ s: ChainVerify.State) {
        Task { @MainActor in shared.state = s }
    }
}

/// The one Helios session.
actor ChainVerifySession {
    static let shared = ChainVerifySession()

    #if canImport(HeliosShim)
    private var session: OpaquePointer?
    #endif
    /// The hosts the running session was started with: a change of your
    /// nodes starts the next read on a new session.
    private var startedFor: String?
    #if canImport(HeliosShim)
    private var starting: Task<OpaquePointer, Error>?
    #endif
    private var startingFor: String?
    private var lastFailure: Date?
    /// When a node's answer last failed its proof.
    private var disprovedAt: Date?
    private var lastRead = Date.distantPast
    private var idle: Task<Void, Never>?
    /// The Tor address the running session reaches the public hosts by: a
    /// new Tor run listens on another port, and the session is started again.
    private var startedProxy: String?
    /// Requests each session is still answering, and sessions stopped while
    /// they were: freed only once the last request has come back, because a
    /// read still awaiting one holds the pointer.
    private var inFlight: [UInt: Int] = [:]
    private var retired: Set<UInt> = []
    private var execHost: String?
    private var execOwn = false

    func read(_ method: String, _ params: String) async -> Any? {
        // The node that lied is the one the caller would read next.
        if ChainVerify.disproved(at: disprovedAt, now: Date()) { return ChainVerifyStore.Disproved() }
        guard ChainVerify.shouldTry(lastFailure: lastFailure, now: Date()) else { return nil }
        #if canImport(HeliosShim)
        do {
            let s = try await ready()
            // The newest block is the session's own: no node is asked.
            if method != "eth_blockNumber" {
                if let execHost { NetworkLedger.shared.record(host: execHost, as: execOwn ? OwnNodeStore.service : nil,
                                                          throughTor: !execOwn) }
            }
            let json: String
            do {
                defer { recordSecond() }
                json = try await call(s, method, params)
            }
            guard let value = ChainVerify.value(json) else { throw Failure(text: "empty answer") }
            lastRead = Date()
            scheduleStop()
            if let block = try? await call(s, "eth_blockNumber", "[]"),
               let n = OwnNode.quantity(ChainVerify.value(block) as? String) {
                ChainVerifyModel.publish(.verified(block: n))
            }
            await keepCheckpoint(s)
            return value
        } catch {
            let raw = (error as? Failure)?.text ?? "\(error)"
            // A refusal is the node's answer; a session stopped or replaced
            // under this read is not a failure of the chain's.
            if ChainVerify.isRefusal(raw) || raw == "stopped" || raw == Self.superseded { return nil }
            NSLog("chainVerify| %@ not checked: %@", method, raw)
            lastFailure = Date()
            stop()
            ChainVerifyModel.publish(.notVerified(ChainVerify.reason(raw)))
            if ChainVerify.isDisproof(raw) {
                disprovedAt = Date()
                return ChainVerifyStore.Disproved()
            }
            return nil
        }
        #else
        return nil
        #endif
    }

    struct Failure: Error { let text: String }
    private static let superseded = "superseded"

    /// The node asked for proofs. DEBUG can point it at a node that answers
    /// for another chain (`-chainVerifyProbe lie`), whose answers must not
    /// prove.
    private static func execution(own: String?) -> String {
        #if DEBUG
        if let lie = UserDefaults.standard.string(forKey: "chainVerify.execution") { return lie }
        #endif
        return ChainVerify.execution(own: own)
    }

    private static var syncWait: Int {
        #if DEBUG
        let wait = UserDefaults.standard.integer(forKey: "chainVerify.syncWait")
        if wait > 0 { return wait }
        #endif
        return ChainVerify.syncWait
    }

    private static var direct: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "chainVerify.direct")
        #else
        return false
        #endif
    }

    private static func torProxy() async -> String? {
        await TorClient.shared.proxyURL(isolation: "chain-verification")
    }

    #if DEBUG
    /// Forget the cool-off and the session, for a probe's next read.
    func reset() {
        lastFailure = nil
        disprovedAt = nil
        stop()
    }
    #endif

    #if canImport(HeliosShim)
    /// The running session for your nodes as they are now; the reads that
    /// arrive while it starts wait on that one start, never start another.
    private func ready() async throws -> OpaquePointer {
        let nodes = OwnNodeStore.settings
        let ownExec = nodes.address(for: ChainVerify.chainId)
        let ownBeacon = nodes.address(for: ChainVerify.beaconKey)
        let key = Self.execution(own: ownExec) + "|" + ChainVerify.beacon(own: ownBeacon)
        if let s = session, startedFor == key {
            guard let was = startedProxy else { return s }
            let now = await Self.torProxy()
            if now == was, session == s { return s }
            if session == s { stop() }
            if let s = session, startedFor == key, startedProxy == now { return s }
        }
        if let starting, startingFor == key { return try await starting.value }
        stop()
        let start = Task { try await self.start(ownExec: ownExec, ownBeacon: ownBeacon, key: key) }
        starting = start
        startingFor = key
        defer { if startingFor == key { starting = nil; startingFor = nil } }
        return try await start.value
    }

    private func start(ownExec: String?, ownBeacon: String?, key: String) async throws -> OpaquePointer {
        let execution = Self.execution(own: ownExec)
        let beacon = ChainVerify.beacon(own: ownBeacon)
        ChainVerifyModel.publish(.checking)

        // Your own node and beacon node are reached directly (a home node is
        // on your own network); the public ones through Tor, or not at all.
        func proxy(own: Bool) async throws -> String? {
            if own || Self.direct { return nil }
            guard let p = await Self.torProxy() else { throw Failure(text: "tor did not connect") }
            return p
        }
        let execProxy = try await proxy(own: ownExec != nil)
        let beaconProxy = try await proxy(own: ownBeacon != nil)

        var cp = ChainVerify.usable(ChainVerifyStore.checkpoint, now: Date())
        if cp == nil, let root = await ChainVerifyStore.fetchCheckpoint(from: beacon, own: ownBeacon != nil) {
            cp = ChainVerify.Checkpoint(root: root, at: Date())
            ChainVerifyStore.keep(cp!)
        }
        guard let cp else { throw Failure(text: "no checkpoint") }

        var config: [String: Any] = ["consensus": beacon, "execution": execution,
                                     "checkpoint": cp.root, "syncWait": Self.syncWait]
        config["consensusProxy"] = beaconProxy
        config["executionProxy"] = execProxy
        // Only beside the public node: the probe's lying node stands alone,
        // or the second would prove what the lie could not.
        // `-chainVerify.second YES` puts it back, to try a node that is down.
        var beside = execution == ChainVerify.publicExecution
        #if DEBUG
        beside = beside || UserDefaults.standard.bool(forKey: "chainVerify.second")
        #endif
        if beside {
            config["executionSecond"] = ChainVerify.executionSecond(own: ownExec)
        }
        let data = try JSONSerialization.data(withJSONObject: config)
        let text = String(decoding: data, as: UTF8.self)
        var error: UnsafeMutablePointer<CChar>?
        guard let s = helios_start(text, &error) else {
            let why = error.map { String(cString: $0) } ?? "did not start"
            helios_free(error)
            throw Failure(text: why)
        }
        // Your nodes changed while this one started: another start is under
        // way, and this session is nobody's.
        guard startingFor == key, session == nil else {
            Self.free(s)
            throw Failure(text: Self.superseded)
        }
        if let host = URL(string: beacon)?.host() {
            NetworkLedger.shared.record(host: host, as: ownBeacon != nil ? OwnNodeStore.service : nil,
                                        throughTor: beaconProxy != nil)
        }
        execHost = URL(string: execution)?.host()
        execOwn = ownExec != nil
        session = s
        startedFor = key
        startedProxy = execProxy ?? beaconProxy
        NSLog("chainVerify| started · %@ · %@", URL(string: beacon)?.host() ?? beacon,
              String(cString: heliosshim_version()))
        return s
    }

    /// Keeps the newest finalized checkpoint once a day, so the next session
    /// never needs to trust a host for one.
    private func keepCheckpoint(_ s: OpaquePointer) async {
        if let kept = ChainVerifyStore.checkpoint, Date().timeIntervalSince(kept.at) < 86_400 { return }
        guard let json = try? await call(s, "helios_checkpoint", "[]"),
              let root = ChainVerify.value(json) as? String, ChainVerify.isRoot(root) else { return }
        ChainVerifyStore.keep(ChainVerify.Checkpoint(root: root.lowercased(), at: Date()))
    }

    /// A request on `s`, counted, so a stop while it runs waits for it.
    private func call(_ s: OpaquePointer, _ method: String, _ params: String) async throws -> String {
        let id = UInt(bitPattern: s)
        guard session == s else { throw Failure(text: "stopped") }
        inFlight[id, default: 0] += 1
        defer {
            inFlight[id, default: 1] -= 1
            if inFlight[id] == 0 {
                inFlight[id] = nil
                if retired.remove(id) != nil { Self.free(s) }
            }
        }
        return try await Self.request(s, method, params)
    }

    /// Ends a session off the actor: stopping joins Helios's threads.
    private static func free(_ s: OpaquePointer) {
        let p = UInt(bitPattern: s)
        DispatchQueue.global(qos: .utility).async {
            helios_stop(OpaquePointer(bitPattern: p))
        }
    }

    private final class Reply: @unchecked Sendable {
        let continuation: CheckedContinuation<String, Error>
        init(_ c: CheckedContinuation<String, Error>) { continuation = c }
    }

    private static func request(_ s: OpaquePointer, _ method: String, _ params: String) async throws -> String {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<String, Error>) in
            let ctx = Unmanaged.passRetained(Reply(c)).toOpaque()
            helios_request(s, method, params, ctx) { ctx, ok, json in
                guard let ctx else { return }
                let reply = Unmanaged<Reply>.fromOpaque(ctx).takeRetainedValue()
                let text = json.map { String(cString: $0) } ?? "null"
                if ok { reply.continuation.resume(returning: text) }
                else { reply.continuation.resume(throwing: Failure(text: (ChainVerify.value(text) as? String) ?? text)) }
            }
        }
    }
    #endif

    /// The receipt for the second node, only when Helios did ask it.
    private var secondRecorded: UInt64 = 0
    private func recordSecond() {
        #if canImport(HeliosShim)
        let asked = helios_second_asked()
        guard asked > secondRecorded else { return }
        secondRecorded = asked
        if let host = URL(string: ChainVerify.publicExecutionSecond)?.host() {
            NetworkLedger.shared.record(host: host, throughTor: !Self.direct)
        }
        #endif
    }

    private func scheduleStop() {
        idle?.cancel()
        idle = Task { [weak self] in
            try? await Task.sleep(for: .seconds(ChainVerify.idleStop))
            guard !Task.isCancelled else { return }
            await self?.stopIfIdle()
        }
    }

    private func stopIfIdle() {
        guard Date().timeIntervalSince(lastRead) >= ChainVerify.idleStop else { return }
        stop()
    }

    private func stop() {
        #if canImport(HeliosShim)
        if let s = session {
            session = nil
            startedFor = nil
            startedProxy = nil
            if inFlight[UInt(bitPattern: s)] != nil { retired.insert(UInt(bitPattern: s)) }
            else { Self.free(s) }
        }
        #endif
    }
}
