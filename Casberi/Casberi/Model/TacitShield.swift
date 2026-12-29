import CryptoKit
import Foundation
import Observation

/// MAKING TAC PRIVATE, IN CASBERI (user, 2026-11-25: "i
/// thought we were going to make tacit option to make private is not in tacit
/// website. like so its a simpler ui").
///
/// Public TAC in your co-signer's wallet moves to the Tacit chain as private
/// TAC. Tacit's own code proves the deposit on this phone; your co-signer
/// signs one permit for exactly the amount and the leader's fee, checked
/// first (`TacitPermit`); the leader sweeps it and puts the deposit in a
/// block, about a minute later. A deposit no block takes goes back to Tacit's
/// DeFi pool under your key, which the page reads.
///
/// The first deposit asks your co-signer to sign Tacit's message once more,
/// as Tacit's own site does before money goes to a key: a wallet that signs
/// differently each time could not reach the account again.
@MainActor
@Observable
final class TacitShield {

    static let shared = TacitShield()

    enum Step: Equatable {
        case idle
        case quoting
        case ready
        /// Your wallet signs Tacit's message: the account opens at the hold.
        case opening
        case proving
        /// **PROVED BEHIND THE SHEET, WAITING FOR YOU (user,
        /// 2026-11-27: "if it needs that long it should be in the
        /// background").** The proof ran while you were elsewhere; the
        /// co-signer's signature needs you, so it waits for the sheet again.
        case readyToSign
        case signing(done: Int, of: Int)
        case handing
        case arriving
        case landed
        case failed(String)
    }

    private(set) var step: Step = .idle {
        didSet { Self.followAway(step) }
    }
    /// Closes the sheet once the co-signer has signed; nil where it stays.
    var onAway: (() -> Void)?

    /// **BEHIND ITS SHEET:** once handed, the capsule's run
    /// hears the rest from here, the sheet being gone.
    private static func followAway(_ step: Step) {
        let steps = PrivateSendSteps.shared
        guard steps.awayFrom == .tacitIn else { return }
        switch step {
        case .readyToSign: steps.mark(.signing, from: .tacitIn)
        case .arriving, .landed: steps.finish(from: .tacitIn)
        case .failed(let why): steps.fail(why, from: .tacitIn)
        default: break
        }
    }

    /// The proof is done and the sheet is gone: wait for you to open it and
    /// hold to sign. A proof's deposit stands an hour (`deadline`), so a
    /// wait past 50 minutes asks for a new one.
    private func waitIfAway() async throws {
        guard PrivateSendSteps.shared.awayFrom == .tacitIn else { return }
        let since = Date()
        step = .readyToSign
        // **IT WAITS ON YOU, AND SAYS SO (user, 2026-11-27: "in
        // the toasts it says your cosigner signs but nothing happens").**
        // The capsule says "Ready to sign"; in Casberi with Move closed, the
        // page comes back by itself, Hold to sign in its foot.
        PrivateSendSteps.shared.waitOnYou(String(localized: "Ready to sign · tap"), from: .tacitIn)
        Self.onReadyToSign?()
        let tac = TacitAccountRows.amount(Double(units) / 1e8)
        Task { await Notifications.outcome(.needsYou, id: "tacit:sign:\(Int(since.timeIntervalSince1970))", place: TacitAccount.name,
                                           body: String(localized: "\(tac) TAC is proved. Open Casberi to sign it with your co-signer"),
                                           mark: TacitAccount.name) }
        await withCheckedContinuation { signGo = $0 }
        if Date().timeIntervalSince(since) > 50 * 60 { throw Stop.tooLong }
    }
    @ObservationIgnored private var signGo: CheckedContinuation<Void, Never>?

    /// Brings Make private back once its proof waits on you; set by its sheet.
    static var onReadyToSign: (() -> Void)?

    /// The sheet is open again and you held to sign.
    func signNow() {
        guard case .readyToSign = step else { return }
        PrivateSendSteps.shared.waitOnYou(nil, from: .tacitIn)
        signGo?.resume()
        signGo = nil
    }
    private(set) var quote: TacitEngineWire.ShieldQuote?
    private(set) var units: UInt64 = 0
    private(set) var proveMs: Int?

    /// Deposits handed and not yet landed, by the leader's id: shown as
    /// "Arriving" on the page until the chain takes them.
    struct Arriving: Codable, Equatable, Identifiable {
        let id: String
        let tac: Double
        let at: Date
        /// Whose Tacit account it goes to; nil on one kept before 2026-12-15.
        var coSigner: String?
    }
    private(set) var arriving: [Arriving] = []

    private static let arrivingKey = "tacit.shield.arriving.v1"
    private static func alikeKey(_ coSigner: String) -> String { "tacit.signsAlike.v1.\(coSigner.lowercased())" }

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.arrivingKey),
           let kept = try? JSONDecoder().decode([Arriving].self, from: data) {
            arriving = kept.filter { Date.now.timeIntervalSince($0.at) < Self.follows }
        }
    }

    /// TAC (a decimal amount) in the chain's 8-decimal units.
    static func units(_ tac: Double) -> UInt64? {
        guard tac.isFinite, tac > 0 else { return nil }
        return UInt64((tac * 1e8).rounded(.down))
    }

    /// What `tac` would cost and land as now. **No account need be open
    /// (user, 2026-11-27: "you sign before you read the fee"):**
    /// the fee is the chain's, the same for everyone, so it is read before
    /// any signature and the account is opened at the hold.
    func quote(tac: Double) async {
        // The demo reaches nothing: its quote is the one read off the chain
        // on 2026-11-25 for 23.85 TAC, scaled (the fee does not scale).
        if DemoMode.isActive, let u = Self.units(tac) {
            units = u
            quote = .init(fee: "0x17a602", arrives: "0x" + String(UInt64(Double(u) * 0.99915), radix: 16),
                          cap: "0x174876e800", sweepFee: "0x641c508f683c00")
            step = .ready
            return
        }
        guard let u = Self.units(tac) else { quote = nil; step = .idle; return }
        units = u
        step = .quoting
        do {
            quote = try await TacitEngine.shared.shieldQuote(units: u)
            // The return slot's public logs, fetched while you read the fee.
            Task { await TacitAccount.shared.warmIfStale(within: 120) }
            if units == u {
                step = .ready
                proveAhead()
            }
        } catch {
            step = .failed(String(localized: "Tacit could not be reached"))
        }
    }

    /// Where the TAC comes from: your co-signer's wallet, by a permit it
    /// signs, or your Casberi account, by a send to the deposit's inbox
    /// (user, 2026-11-25: "if a user is going to swap in casberi why not swap
    /// into casberi account", then "ok great" to making it private from there).
    enum Source: Equatable { case wallet, account }

    /// Proves, checks, asks the co-signer, hands it to the leader, and waits.
    /// **THE ACCOUNT OPENS AT THE HOLD:** closed, your wallet
    /// signs Tacit's message now, after you have seen the fee, never before.
    func send(coSigner: String, from source: Source = .wallet) async {
        guard case .ready = step, units > 0 else { return }
        TacitAccount.shared.ownMoveStarted()
        defer {
            justOpened = false
            Task { await TacitAccount.shared.readAfterMove() }
        }
        if !TacitEngine.shared.isOpen {
            step = .opening
            let opening = Date()
            // Opened, not read: the proof reads what it needs.
            await TacitAccount.shared.open(coSigner: coSigner, forMove: true)
            for _ in 0..<360 where !TacitEngine.shared.isOpen && TacitAccount.shared.isBusy {
                try? await Task.sleep(for: .milliseconds(500))
            }
            let took = String(format: "%.1f", Date().timeIntervalSince(opening))
            TacitTiming.log.log("tacitShield| opened at the hold in \(took, privacy: .public) s, signing included")
            justOpened = true
            guard TacitEngine.shared.isOpen else { step = .failed(String(localized: "Your Tacit account didn't open. Try again")); return }
            step = .ready
        }
        guard let quote else { return }
        if source == .account { await sendFromAccount(coSigner: coSigner, quote: quote); return }
        let alikeDone = UserDefaults.standard.bool(forKey: Self.alikeKey(coSigner))
        let signatures = alikeDone ? 1 : 2
        do {
            // 1. Proved on this phone, most often already while you read the fee.
            let (proved, chainInbox) = try await provedNow()
            proveMs = proved.proveMs
            // 2. Checked against the chain itself, before the wallet is asked:
            // the permit's nonce and your TAC, read at once.
            async let nonceRead = Self.nonce(of: coSigner)
            async let balanceRead = Self.balance(of: coSigner)
            let nonce = try await nonceRead
            let balance = try await balanceRead
            if let problem = TacitPermit.check(proved: proved, quote: quote, coSigner: coSigner, owner: coSigner,
                                               units: units, chainInbox: chainInbox, balance: balance, now: .now) {
                throw Stop.refused(problem)
            }
            try await waitIfAway()
            // 3. The first time, Tacit's message once more: the same key.
            if !alikeDone {
                step = .signing(done: 0, of: signatures)
                var again = try await TacitPocket.signIn(coSigner: coSigner)
                defer { for i in again.indices { again[i] = 0 } }
                guard TacitAccount.shared.isKey(again) else { throw Stop.signsDifferently }
                UserDefaults.standard.set(true, forKey: Self.alikeKey(coSigner))
            }
            // 4. The permit, for exactly what was checked.
            step = .signing(done: signatures - 1, of: signatures)
            guard let value = TacitPermit.number(proved.value) else { throw Stop.unreadable }
            let data = TacitPermit.typedData(owner: coSigner, spender: chainInbox, value: value, nonce: nonce,
                                             deadline: proved.deadline)
            guard let digest = TacitPermit.digest(data),
                  let json = try? JSONSerialization.data(withJSONObject: data),
                  let text = String(data: json, encoding: .utf8) else { throw Stop.unreadable }
            let tac = Double(units) / 1e8
            let signature = try await SignerRequestSheet.signs(
                String(localized: "Your co-signer signs \(TacitAccountRows.amount(tac)) TAC to Tacit"),
                method: "eth_signTypedData_v4", params: [coSigner, text], digest: digest, signer: coSigner)
            guard signature.count == 65 else { throw Stop.unreadable }
            // 5. Handed to the leader.
            step = .handing
            let handed = try await Self.handed { try await TacitEngine.shared.shieldHand(.init(
                owner: coSigner, v: Int(signature[64]),
                r: "0x" + Keccak256.hexString(Array(signature[0..<32])),
                s: "0x" + Keccak256.hexString(Array(signature[32..<64])))) }
            TacitShieldKept.save(handed.kept, id: handed.id)
            arrives(handed.id, tac: tac, coSigner: coSigner)
            step = .arriving
            Task { await self.watch(handed.id) }
        } catch is CancellationError {
            step = .ready
        } catch let stop as Stop {
            step = .failed(stop.words)
        } catch {
            step = .failed(TacitAccount.words(error))
        }
    }

    /// From your Casberi account: proved, checked, the deposit handed to the
    /// leader first (a refusal costs nothing), then your account sends the
    /// TAC to its inbox as any send goes, Face ID and your co-signer's
    /// approval included.
    private func sendFromAccount(coSigner: String, quote: TacitEngineWire.ShieldQuote) async {
        guard let account = YourAccountKey.address else { step = .failed(Stop.unreadable.words); return }
        let alikeDone = UserDefaults.standard.bool(forKey: Self.alikeKey(coSigner))
        do {
            let (proved, chainInbox) = try await provedNow()
            proveMs = proved.proveMs
            let balance = try await Self.balance(of: account)
            if let problem = TacitPermit.checkTransfer(proved: proved, quote: quote, units: units,
                                                       chainInbox: chainInbox, balance: balance) {
                throw Stop.refused(problem)
            }
            try await waitIfAway()
            // The first time, Tacit's message once more: the same key.
            if !alikeDone {
                step = .signing(done: 0, of: 2)
                var again = try await TacitPocket.signIn(coSigner: coSigner)
                defer { for i in again.indices { again[i] = 0 } }
                guard TacitAccount.shared.isKey(again) else { throw Stop.signsDifferently }
                UserDefaults.standard.set(true, forKey: Self.alikeKey(coSigner))
            }
            step = .handing
            let handed = try await Self.handed { try await TacitEngine.shared.shieldOffer() }
            TacitShieldKept.save(handed.kept, id: handed.id)
            // Your account's own send: TAC, exactly the amount, to the inbox
            // the chain's contract named.
            step = .signing(done: alikeDone ? 0 : 1, of: alikeDone ? 1 : 2)
            let wei = TacitPermit.text(Decimal(units) * pow(Decimal(10), 10))
            let payment = YourAccountOp.Payment(network: YourAccountOp.ethereum,
                                                token: .init(symbol: "TAC", decimals: 18, contract: TacitPermit.token),
                                                amount: wei, to: EIP55.checksum(chainInbox), toName: "Tacit")
            // **WRITTEN DOWN AS IT LEAVES (2026-12-15),** not once it is seen
            // two minutes later: Casberi closed in between forgot a deposit
            // whose TAC was already in Tacit's inbox.
            let tac = Double(units) / 1e8
            let id = handed.id
            let sent: YourAccountChain.Sent
            do {
                sent = try await YourAccountChain.send([payment], reason: String(localized: "Make private"), stage: { stage in
                    if stage == .sending { await self.arrives(id, tac: tac, coSigner: coSigner) }
                })
            } catch {
                // It did not go: nothing arrives. What was kept stays.
                arriving.removeAll { $0.id == id }
                keepArriving()
                throw error
            }
            if case .dryRun = sent.outcome {
                finish(id)
                throw Stop.unreadable
            }
            arrives(id, tac: tac, coSigner: coSigner)
            step = .arriving
            Task { await self.watch(id) }
        } catch is CancellationError {
            step = .ready
        } catch let stop as Stop {
            step = .failed(stop.words)
        } catch {
            step = .failed(TacitAccount.words(error))
        }
    }

    /// The longest the proof and the return path's slot may take. Asked
    /// after the DeFi read, about ten seconds; cold, through Tor, about three
    /// minutes. Past this the sheet says so and offers Try again, never a
    /// spinner that does not end (user, 2026-11-25: "just stays on this
    /// screen forever spinning"). The engine's read keeps going, so a second
    /// try picks up its answer.
    static let proveLimit: Double = 240
    /// The account opened for this deposit: its proof reads the pool first.
    @ObservationIgnored private var justOpened = false

    /// When the proof began, for the seconds the sheet counts.
    private(set) var provingSince: Date?

    /// **PROVED WHILE YOU READ THE FEE (user, 2026-11-28: "lets
    /// do all", of "cut the wait after you sign").** Once a quote stands and
    /// the account is open, the deposit is proved for that amount; Hold then
    /// goes straight to your co-signer. A proof sends nothing (reads only),
    /// so one for an amount you change is simply not used. Every proof runs
    /// after the last one ends: the engine keeps one proved deposit, and the
    /// newest asked for must be the one it keeps when Hold hands it.
    @MainActor private final class Ahead {
        let units: UInt64
        let at = Date()
        var task: Task<(TacitEngineWire.ShieldProved, String), Error>?
        var proved: (TacitEngineWire.ShieldProved, String)?
        init(units: UInt64) { self.units = units }
        /// Asked within half an hour: the deposit's permit stands an hour.
        var fresh: Bool { Date().timeIntervalSince(at) < 30 * 60 }
    }
    @ObservationIgnored private var ahead: Ahead?
    /// The last proof asked for, kept apart from `ahead` (which a reset or a
    /// send clears): the next one waits for it whatever became of it.
    @ObservationIgnored private var lastProof: Task<(TacitEngineWire.ShieldProved, String), Error>?

    /// Starts the proof for the amount quoted, if none stands for it.
    func proveAhead() {
        guard !DemoMode.isActive, TacitEngine.shared.isOpen, case .ready = step, units > 0 else { return }
        if let a = ahead, a.units == units, a.fresh { return }
        _ = startProof(units: units)
    }

    /// The leader asked more for the proof than the fee you were shown.
    private static func feeRose(_ error: Error) -> Bool { (error as? TacitEngineWire.Failure)?.name == "FeeRose" }

    @discardableResult
    private func startProof(units: UInt64) -> Ahead {
        let previous = lastProof, shown = quote?.fee
        let a = Ahead(units: units)
        a.task = Task { @MainActor in
            _ = try? await previous?.value
            let t = Date()
            guard let shown else { throw Stop.proofFailed }
            let p = try await TacitEngine.shared.shieldProve(units: units, fee: shown)
            let inbox = try await Self.inbox(p)
            let took = String(format: "%.1f", Date().timeIntervalSince(t))
            TacitTiming.log.log("tacitShield| proved \(a === self.ahead ? "ahead" : "(replaced)", privacy: .public) in \(took, privacy: .public) s")
            a.proved = (p, inbox)
            return (p, inbox)
        }
        ahead = a
        lastProof = a.task
        return a
    }

    /// The proof for the amount being sent and the inbox it names: the one
    /// made ahead when it stands, else made now, never past `proveLimit`.
    /// Only a proof still to be waited on says Proving (and goes behind the
    /// sheet); one already made goes straight to your co-signer.
    private func provedNow() async throws -> (TacitEngineWire.ShieldProved, String) {
        let a: Ahead
        if let made = ahead, made.units == units, made.fresh { a = made } else { a = startProof(units: units) }
        defer { if ahead === a { ahead = nil } }
        if let done = a.proved {
            TacitTiming.log.log("tacitShield| proof was ready at the hold")
            return done
        }
        guard let task = a.task else { throw Stop.proofFailed }
        step = .proving
        provingSince = a.at
        defer { provingSince = nil }
        let once = Once()
        let limit = max(5, (justOpened ? 600 : Self.proveLimit) - Date().timeIntervalSince(a.at))
        return try await withCheckedThrowingContinuation { cont in
            Task { @MainActor in
                do {
                    let p = try await task.value
                    if once.take() { cont.resume(returning: p) }
                } catch is CancellationError {
                    if once.take() { cont.resume(throwing: CancellationError()) }
                } catch let stop as Stop {
                    if once.take() { cont.resume(throwing: stop) }
                } catch {
                    if once.take() { cont.resume(throwing: Self.feeRose(error) ? Stop.refused(.feeRose) : Stop.proofFailed) }
                }
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(limit))
                if once.take() { cont.resume(throwing: Stop.tooLong) }
            }
        }
    }

    /// The permit's nonce for `owner` on TAC's contract.
    private static func nonce(of owner: String) async throws -> Decimal {
        guard let data = TacitPermit.noncesCall(owner),
              let word = await ethCall(to: TacitPermit.token, data: data),
              let nonce = TacitPermit.number(word) else { throw Stop.notRead(.contract) }
        return nonce
    }

    @MainActor private final class Once {
        private var taken = false
        func take() -> Bool { if taken { return false }; taken = true; return true }
    }

    /// How long a deposit not yet landed is followed and drawn "On its way".
    private static let follows: TimeInterval = 48 * 3600

    private func arrives(_ id: String, tac: Double, coSigner: String) {
        guard !arriving.contains(where: { $0.id == id }) else { return }
        arriving.append(Arriving(id: id, tac: tac, at: .now, coSigner: coSigner))
        keepArriving()
    }

    /// **A DEPOSIT OUTLIVES THE APP (2026-12-15).** Its watch was a task that
    /// died with Casberi: reopened, the row stood "On its way" for three hours
    /// and vanished, landed or not, and what was kept to hand it over again
    /// was never read. Every wallet pass takes up each one not being watched.
    func resume() {
        guard !DemoMode.isActive, !inFlight else { return }
        for a in arriving where !watching.contains(a.id) { Task { await watch(a.id) } }
    }
    @ObservationIgnored private var watching: Set<String> = []
    /// Handed over again this launch, at most once each ten minutes.
    @ObservationIgnored private var again: [String: Date] = [:]

    /// The leader no longer has it: handed over again from what was kept.
    /// True once its note is found landed.
    private func handAgain(_ id: String) async -> Bool {
        if let last = again[id], Date().timeIntervalSince(last) < 600 { return false }
        guard let kept = TacitShieldKept.read(id) else { return false }
        again[id] = .now
        do {
            let landed = try await TacitEngine.shared.shieldAgain(kept: kept)
            privateLog("tacitShield| %@… the leader had lost it | %@", String(id.prefix(10)), landed ? "already landed" : "handed again")
            return landed
        } catch {
            privateLog("tacitShield| %@… could not be handed again | %@", String(id.prefix(10)), String(describing: error))
            return false
        }
    }

    /// Asks the leader every few seconds until the deposit lands or is
    /// refused; then the page reads the chain again, if the account is open.
    func watch(_ id: String) async {
        guard watching.insert(id).inserted else { return }
        defer { watching.remove(id) }
        let coSigner = arriving.first { $0.id == id }?.coSigner
        let began = Date()
        while Date().timeIntervalSince(began) < 30 * 60 {
            try? await Task.sleep(for: followWait(5))
            guard let s = try? await TacitEngine.shared.shieldStatus(id: id) else { continue }
            var landed = s.ok && s.status == "landed"
            if !s.ok, s.http == 404 { landed = await handAgain(id) }
            if landed {
                // Said while you are away, as Railgun's and Aztec's are.
                let tac = arriving.first { $0.id == id }?.tac
                Task { await Notifications.outcome(.readyToUse, id: "tacit:in:" + id, place: TacitAccount.name,
                                                   body: tac.map { String(localized: "\(TacitAccountRows.amount($0)) TAC is private on the Tacit chain") }
                                                       ?? String(localized: "Your TAC is private on the Tacit chain"),
                                                   mark: TacitAccount.name) }
                finish(id)
                if step == .arriving { step = .landed }
                if TacitEngine.shared.isOpen, let coSigner, let chain = await TacitPocket.chain(coSigner: coSigner) {
                    TacitAccount.shared.applyChain(chain, coSigner: coSigner)
                }
                return
            }
            if s.status == "refused" {
                Task { await Notifications.outcome(.moveFailed, id: "tacit:in:" + id, place: TacitAccount.name,
                                                   body: String(localized: "Tacit refused. It returns to your DeFi pool."),
                                                   mark: TacitAccount.name) }
                finish(id)
                if step == .arriving { step = .failed(String(localized: "Tacit refused. It returns to your DeFi pool.")) }
                return
            }
        }
    }

    /// Proved, signing or handing: nothing starts it again, nothing resets it.
    var inFlight: Bool {
        switch step {
        case .opening, .proving, .readyToSign, .signing, .handing: true
        default: false
        }
    }

    func reset() {
        guard !inFlight else { return }
        step = .idle
        quote = nil
        units = 0
        proveMs = nil
        ahead = nil
    }

    private func finish(_ id: String) {
        arriving.removeAll { $0.id == id }
        keepArriving()
        TacitShieldKept.forget(id)
    }

    private func keepArriving() {
        if let data = try? JSONEncoder().encode(arriving) { UserDefaults.standard.set(data, forKey: Self.arrivingKey) }
    }

    enum Stop: Error {
        case unreadable
        /// A chain read after the proof that did not answer, three tries.
        case notRead(Read)
        case proofFailed
        case notTaken
        case refused(TacitPermit.Problem)
        case signsDifferently
        case tooLong

        var words: String {
            switch self {
            case .tooLong: return String(localized: "Tacit took too long. Try again")
            case .unreadable: return String(localized: "Tacit could not be read")
            case .notRead(.inbox): return String(localized: "Couldn't read Tacit's inbox. Try again")
            case .notRead(.contract): return String(localized: "Couldn't read the TAC contract. Try again")
            case .notRead(.balance): return String(localized: "Couldn't read your TAC. Try again")
            case .proofFailed: return String(localized: "Tacit couldn't make the proof. Try again")
            case .notTaken: return String(localized: "Tacit didn't take the deposit. Try again")
            case .signsDifferently: return String(localized: "Your co-signer's signatures vary, so it can't hold a Tacit key")
            case .refused(let p):
                switch p {
                case .notEnough: return String(localized: "More than it holds")
                case .feeRose: return String(localized: "Tacit's fee rose. Try again for a new quote")
                case .overCap: return String(localized: "More than Tacit takes in one deposit")
                default: return String(localized: "This deposit didn't check out, so nothing was asked")
                }
            }
        }
    }

    /// One `eth_call` at the Ethereum node the engine reads, through its funnel.
    enum Read: Sendable { case inbox, contract, balance }

    /// The inbox the chain's own contract names for this proof.
    private static func inbox(_ proved: TacitEngineWire.ShieldProved) async throws -> String {
        guard let data = TacitPermit.inboxCall(proved.deposit, back: proved.back),
              let word = await ethCall(to: TacitChain.blocks, data: data),
              let inbox = TacitPermit.address(fromWord: word) else { throw Stop.notRead(.inbox) }
        return inbox
    }

    /// The TAC an address holds, in wei, asked up to three times.
    private static func balance(of address: String) async throws -> Decimal {
        for attempt in 0..<3 {
            if attempt > 0 { try await Task.sleep(for: .seconds(Double(attempt))) }
            if let tac = await TacitPocket.publicTAC(of: address) { return Decimal(tac) * pow(Decimal(10), 18) }
        }
        throw Stop.notRead(.balance)
    }

    /// The leader's answer; any refusal of its own is "didn't take it".
    private static func handed<T>(_ hand: () async throws -> T) async throws -> T {
        do { return try await hand() }
        catch is CancellationError { throw CancellationError() }
        catch { throw Stop.notTaken }
    }

    /// One `eth_call`, asked up to three times: a public node that refuses
    /// once (it is shared, and the engine has just read it hard) is not an
    /// answer.
    static func ethCall(to: String, data: String) async -> String? {
        for attempt in 0..<3 {
            if attempt > 0 { try? await Task.sleep(for: .seconds(Double(attempt))) }
            if let word = await ethCallOnce(to: to, data: data) { return word }
        }
        return nil
    }

    private static func ethCallOnce(to: String, data: String) async -> String? {
        #if DEBUG && targetEnvironment(simulator)
        if MoneyRehearsal.isOn { return MoneyRehearsal.shared.ethCall(data) }
        #endif
        guard let url = URL(string: TacitNetwork.ethereum.rpcUrl) else { return nil }
        let body: [String: Any] = ["jsonrpc": "2.0", "id": 1, "method": "eth_call", "params": [["to": to, "data": data], "latest"]]
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 30
        guard let (data, http) = await IngestSupport.sendRequest(request, service: TacitEngine.service), http.statusCode == 200,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = object["result"] as? String, result.count == 66 else { return nil }
        return result
    }
}

/// A handed deposit, kept as the chain client keeps it until it lands: the
/// proof, its public signals and the permit, so it can be handed again.
/// Kept in the Keychain on this device only.
enum TacitShieldKept {
    static func key(_ id: String) -> String { "tacit.shield.kept.v1.\(id)" }
    static func save(_ kept: String, id: String) { TokenVault.set(kept, for: key(id)) }
    static func read(_ id: String) -> String? { TokenVault.get(key(id)) }
    static func forget(_ id: String) { TokenVault.delete(key(id)) }
}
