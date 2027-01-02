import Foundation
import Observation

/// BACK TO PUBLIC (user, 2026-11-25: "lets do that", of Tacit's
/// pieces in Move, then "do you want to continue or wait for me?").
///
/// Private TAC on the Tacit chain goes out to an Ethereum address, yours or
/// one you type (2026-12-14), in Tacit's own two steps (`TacitBlocks`):
///
/// 1. **Out of the Tacit chain.** Tacit's code proves the withdrawal on this
///    phone with the Tacit key and hands it to the leader. No wallet signs:
///    the proof is the spend. When a block takes it, Tacit's contract OWES
///    the address the TAC (`owed(address)`).
/// 2. **Paid out.** Tacit's leader calls `withdraw(address)` for every exit it
///    lands, within minutes and at its own cost (its README; 13 of 13 payouts
///    on 2026-12-01 and 12-02). Only if it has not after `payLimit` does your
///    Casberi account call it, with Face ID, as any of its calls goes
///    (`YourAccountChain.privateCalls`).
///
/// TAC owed and not paid stays owed; the sheet offers Claim whenever the
/// contract owes the address, so a closed sheet loses nothing.
///
/// **SOMEONE ELSE'S IS NEVER CLAIMED FROM YOUR ACCOUNT.** The claim would put
/// your account and their address on one transaction, which is what the
/// private send hides. Tacit's leader pays it, and until it has the send
/// says it is on its way; anyone, them included, may call `withdraw`.
@MainActor
@Observable
final class TacitOut {

    static let shared = TacitOut()

    enum Step: Equatable {
        case idle
        case quoting
        case ready
        /// Your wallet signs Tacit's message: the account opens at the hold.
        case opening
        case proving
        case handing
        /// Handed; waiting for a Tacit block to take it.
        case landing
        /// Owed on Ethereum; your account is paying it out.
        case collecting
        case done
        case failed(String)
    }

    private(set) var step: Step = .idle {
        didSet { tell(step) }
    }
    /// Closes the sheet once proving starts; nil where it stays.
    @ObservationIgnored var onAway: (() -> Void)?
    /// The Send page is on screen.
    @ObservationIgnored var sheetUp = false
    /// A send is under way, so a failure is its own and not a quote's.
    @ObservationIgnored private var sending = false

    /// **THE SEND TELLS ITS OWN STEPS (user, 2026-12-02: "casberi
    /// didn't tell me anything").** The page began the capsule's run, so a
    /// page closed while the account opened left a send with no capsule, and
    /// a failure with no word. From proving on nobody is asked, so
    /// the page closes and the capsule says the rest.
    private func tell(_ step: Step) {
        let steps = PrivateSendSteps.shared
        let plan = TacitOutSheet.plan(collects: payTo == nil)
        var ours: Bool {
            (steps.awayFrom == .tacitOut && steps.away?.isRunning == true)
                || (steps.run?.kind == .move && steps.run?.plan == plan && steps.run?.isRunning == true)
        }
        func begin() {
            // Never over another move's run in its own page.
            guard sending, !ours, sheetUp || steps.run?.isRunning != true else { return }
            steps.forget(.move)
            steps.begin(.move, plan: plan, quiet: true)
            guard onAway != nil || !sheetUp else { return }
            let landed = payTo != nil ? String(localized: "Sent from Tacit")
                : elseTo != nil ? String(localized: "Sent from Tacit") : String(localized: "Back in your account")
            if steps.sendAway(from: .tacitOut, landed: landed), sheetUp { onAway?() }
        }
        switch step {
        case .proving: begin()
        case .handing, .landing: if ours { steps.mark(.sent, from: .tacitOut) }
        case .collecting: if ours { steps.mark(.signing, from: .tacitOut) }
        case .done: if ours { steps.finish(from: .tacitOut) }
        case .failed(let why):
            if !sheetUp { begin() }
            if ours { steps.fail(why, from: .tacitOut) }
        default: break
        }
    }
    private(set) var quote: TacitEngineWire.OutQuote?
    private(set) var units: UInt64 = 0
    /// TAC the contract owes `owedTo` and nobody has collected, 18 decimals.
    private(set) var owedWei: Decimal = 0
    private(set) var owedTo: String?
    private(set) var provingSince: Date?
    /// Set once a withdrawal is handed to the leader, until it is collected:
    /// from then the sheet offers Collect, never a second withdrawal.
    private(set) var handed = false
    /// When the last payout went out, and how much: a node a few blocks
    /// behind still says it is owed, so for three minutes after a payout
    /// nothing is owed here (user, 2026-11-25: a second payout of 0 TAC two
    /// blocks after the first).
    private var paidAt: Date?
    private(set) var paidTAC: Double?
    /// The payout was sent but not yet seen landed: nothing says
    /// "public again" until it is.
    private(set) var paidPending = false

    /// **A TAKE-OUT OUTLIVES THE APP (user, 2026-12-17: "it said tacit was
    /// taking it … but it never took it").** Its watch was a task that died
    /// with Casberi, and Tacit's chain can sit between blocks for half an
    /// hour: reopened, nothing said where the TAC was. Each one handed is
    /// written down here, taken up at every wallet pass for two days, as a
    /// deposit is (`TacitShield.resume`), and drawn on its way until it lands.
    struct Leaving: Codable, Equatable, Identifiable {
        let id: String
        let tac: Double
        /// The Ethereum address, or for a private send the Tacit one.
        let to: String
        let at: Date
        /// A private send to another Tacit account: done once a block takes it.
        let pay: Bool
        /// Back to your account or co-signer: yours to claim if Tacit does not pay it.
        let yours: Bool
        /// Taken by Tacit's chain, owed and not yet paid out.
        var landed = false
    }
    private(set) var leaving: [Leaving] = []
    private static let leavingKey = "tacit.out.leaving.v1"
    /// How long one is followed: two days, as a deposit.
    private static let follows: TimeInterval = 48 * 3600
    /// The send under way's ticket, so a pass never watches it twice.
    @ObservationIgnored private var currentID: String?
    @ObservationIgnored private var watching: Set<String> = []

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.leavingKey),
           let kept = try? JSONDecoder().decode([Leaving].self, from: data) {
            leaving = kept.filter { Date.now.timeIntervalSince($0.at) < Self.follows }
        }
    }

    private func keepLeaving() {
        if let data = try? JSONEncoder().encode(leaving) { UserDefaults.standard.set(data, forKey: Self.leavingKey) }
    }

    private func forgetLeaving(_ id: String?) {
        guard let id else { return }
        leaving.removeAll { $0.id == id }
        keepLeaving()
    }

    /// Handed, and the block that takes it has not come in this long: the
    /// words say Tacit's chain is the wait, not Casberi.
    static let slowBlock: TimeInterval = 5 * 60
    /// When the send under way was handed to Tacit.
    private(set) var handedAt: Date?
    var waitsOnBlock: Bool {
        guard step == .landing, let handedAt else { return false }
        return Date().timeIntervalSince(handedAt) > Self.slowBlock
    }

    /// Ones handed before and not under way now, for Holdings.
    var leftBehind: [Leaving] { leaving.filter { $0.id != currentID || !inFlight } }

    /// **EVERY WALLET PASS TAKES THEM UP.** Lands, then for yours waits for
    /// Tacit to pay it out; past `payLimit` it is left owed, and Holdings
    /// says Ready to claim, where Send's foot is Claim.
    func resume() {
        guard !DemoMode.isActive else { return }
        for l in leaving where !watching.contains(l.id) && !(l.id == currentID && inFlight) {
            Task { await watch(l) }
        }
    }

    private func watch(_ l: Leaving) async {
        guard watching.insert(l.id).inserted else { return }
        defer { watching.remove(l.id) }
        var landed = l.landed
        let began = Date()
        while !landed, Date().timeIntervalSince(began) < 30 * 60 {
            if let s = try? await TacitEngine.shared.shieldStatus(id: l.id) {
                if s.ok, s.status == "landed" { landed = true; break }
                if s.status == "refused" {
                    forgetLeaving(l.id)
                    notifyFailed(Stop.refused.words)
                    return
                }
            }
            // The leader may have forgotten the ticket: owed says it landed.
            if l.yours, let owed = await Self.owed(l.to), owed > 0 { landed = true; break }
            try? await Task.sleep(for: followWait(10))
        }
        guard landed else { return }
        if let i = leaving.firstIndex(where: { $0.id == l.id }), !leaving[i].landed { leaving[i].landed = true; keepLeaving() }
        if l.pay || !l.yours {
            forgetLeaving(l.id)
            await Notifications.outcome(.moveSent, id: "tacit:out:" + l.id, place: TacitAccount.name,
                                        body: String(localized: "\(TacitAccountRows.amount(l.tac)) TAC sent"), mark: TacitAccount.name)
            return
        }
        // Yours: Tacit's leader pays it out within minutes, as a rule.
        var wasOwed = false
        let paying = Date()
        while Date().timeIntervalSince(paying) < Self.payLimit {
            if let owed = await Self.owed(l.to) {
                if owed > 0 { wasOwed = true } else if wasOwed { break }
            }
            try? await Task.sleep(for: followWait(10))
        }
        let owed = await Self.owed(l.to)
        if let owed, owed <= 0 {
            forgetLeaving(l.id)
            await Notifications.outcome(.readyToUse, id: "tacit:out:" + l.id, place: TacitAccount.name,
                                        body: String(localized: "\(TacitAccountRows.amount(l.tac)) TAC is public again"), mark: TacitAccount.name)
            await TacitAccount.shared.readPublic()
        } else if let owed, owed > 0 {
            owedWei = owed
            owedTo = l.to
            await Notifications.outcome(.readyToUse, id: "tacit:claim:" + l.id, place: TacitAccount.name,
                                        body: String(localized: "\(TacitAccountRows.amount(l.tac)) TAC is ready to claim"), mark: TacitAccount.name)
        }
    }

    /// Ready to claim: landed, owed to your address, not paid out.
    func claimable(_ l: Leaving) -> Bool { l.yours && l.landed && !watching.contains(l.id) }

    /// Another Tacit account, when this is a private send rather than back
    /// to public: its `tc1…` or `tacit1…` address. Nothing to
    /// collect: the note is theirs once a block takes it.
    var payTo: String?

    /// The Ethereum address this send pays when it is not yours (neither your
    /// account nor your co-signer); your account never claims for it.
    private(set) var elseTo: String?

    /// Paid to someone else, public or private: nothing for you to claim.
    var isToOthers: Bool { payTo != nil || elseTo != nil }

    /// **AGAIN (as Send's):** the last private send,
    /// kept on this phone; Send's To leads with it.
    struct Again: Codable, Equatable {
        let to: String
        let tac: Double
        /// When, so Send can lead with the later of two; nil kept before this was.
        var at: Date? = nil
    }
    private static let againKey = "tacit.again.v1"
    static var again: Again? {
        UserDefaults.standard.data(forKey: againKey).flatMap { try? JSONDecoder().decode(Again.self, from: $0) }
    }
    private static func keepAgain(_ a: Again) {
        if let data = try? JSONEncoder().encode(a) { UserDefaults.standard.set(data, forKey: againKey) }
    }

    /// Whether `text` reads as a Tacit address a private send can take.
    nonisolated static func isTacitAddress(_ text: String) -> Bool { TacitPayLink.isTacitAddress(text) }

    /// `withdraw(address)` on `TacitChain.blocks`, read off Tacit's contract
    /// (keccak256 of the signature, checked against its source 2026-11-25).
    static let withdrawSelector = "51cff8d9"

    static func withdrawCalldata(_ address: String) -> String? {
        let hex = address.lowercased().replacingOccurrences(of: "0x", with: "")
        guard hex.count == 40, hex.allSatisfy(\.isHexDigit) else { return nil }
        return "0x" + withdrawSelector + String(repeating: "0", count: 24) + hex
    }

    /// What `tac` costs and, once the account is open, the most that can go
    /// (the first open quote reads the account's notes, about half a minute
    /// through Tor). **NO ACCOUNT NEED BE OPEN:** the fee is the
    /// chain's, read before any signature, as Make private's is; the
    /// account opens at the hold.
    func quote(tac: Double) async {
        guard let u = TacitShield.units(tac) else { quote = nil; step = .idle; return }
        units = u
        step = .quoting
        let asked = Date()
        do {
            quote = payTo == nil ? try await TacitEngine.shared.outQuote(units: u)
                : try await TacitEngine.shared.payQuote(units: u)
            NSLog("tacitOut| quoted in %.1f s", Date().timeIntervalSince(asked))
            if units == u { step = .ready }
        } catch {
            step = .failed(TacitAccount.actWords(error))
        }
    }

    /// What the contract owes `address` now; Collect stands while it is more
    /// than nothing.
    func readOwed(_ address: String) async {
        if let paidAt, Date().timeIntervalSince(paidAt) < 180 { owedWei = 0; return }
        guard !DemoMode.isActive, let wei = await Self.owed(address) else { return }
        owedWei = wei
        owedTo = address
    }

    /// Read off the contract, no account open: TAC owed from before the app
    /// was last closed is still offered.
    private static func owed(_ address: String) async -> Decimal? {
        let hex = address.lowercased().replacingOccurrences(of: "0x", with: "")
        guard hex.count == 40, hex.allSatisfy(\.isHexDigit) else { return nil }
        let selector = Keccak256.hexString(Array(Keccak256.hash(Array("owed(address)".utf8)).prefix(4))).replacingOccurrences(of: "0x", with: "")
        guard let word = await TacitShield.ethCall(to: TacitChain.blocks, data: "0x" + selector + String(repeating: "0", count: 24) + hex) else { return nil }
        return TacitPermit.number(word)
    }

    /// Proves, hands, waits for the block, then collects to `to`, or for
    /// someone else's address waits for Tacit to pay it.
    func send(to: String) async {
        guard case .ready = step, units > 0 else { return }
        elseTo = payTo == nil && !PrivateMove.isYours(to) ? to : nil
        if elseTo != nil, !PrivateMoney.isAddress(to) { step = .failed(Stop.badAddress.words); return }
        handed = false
        TacitAccount.shared.ownMoveStarted()
        sending = true
        defer {
            sending = false
            Task { await TacitAccount.shared.readAfterMove() }
        }
        do {
            var opened = false
            // **THE ACCOUNT OPENS AT THE HOLD:** you read the fee
            // first; then your co-signer signs Tacit's message, and the most
            // that can go is read from your notes before anything is proved.
            if !TacitEngine.shared.isOpen {
                guard let coSigner = YourAccountFacts.coSigners.first else { throw Stop.notOpen }
                step = .opening
                // Opened, not read: the balances took minutes, and the send
                // waited on them.
                await TacitAccount.shared.open(coSigner: coSigner, forMove: true)
                // Another open already under way: wait for its signature.
                for _ in 0..<360 where !TacitEngine.shared.isOpen && TacitAccount.shared.isBusy {
                    try await Task.sleep(for: .milliseconds(500))
                }
                guard TacitEngine.shared.isOpen else {
                    if case .closed = TacitAccount.shared.phase { throw CancellationError() }
                    throw Stop.notOpen
                }
                opened = true
            }
            step = .proving
            provingSince = .now
            TacitSpendStage.shared.begin()
            do {
                try await proveBounded(to: to, opened: opened)
                provingSince = nil
                TacitSpendStage.shared.end()
            } catch {
                provingSince = nil
                TacitSpendStage.shared.end()
                throw error
            }
            // Only what is owed to you is ever offered as Claim.
            if elseTo == nil { owedTo = to }
            let before = payTo == nil ? await TacitPocket.publicTAC(of: to) : nil
            step = .handing
            let ticket = try await TacitEngine.shared.outHand()
            handed = true
            currentID = ticket.id
            handedAt = .now
            leaving.append(Leaving(id: ticket.id, tac: Double(units) / 1e8, to: payTo ?? to, at: .now,
                                   pay: payTo != nil, yours: payTo == nil && elseTo == nil))
            keepLeaving()
            step = .landing
            try await land(ticket.id)
            if payTo != nil {
                // A pay has nothing to collect: theirs once the block took it.
                paidTAC = Double(units) / 1e8
                handed = false
                forgetLeaving(ticket.id)
                step = .done
                Self.keepAgain(Again(to: payTo ?? "", tac: Double(units) / 1e8, at: .now))
                let sent = TacitAccountRows.amount(Double(units) / 1e8)
                Task { await Notifications.outcome(.moveSent, id: "tacit:pay:" + ticket.id, place: TacitAccount.name,
                                                   body: String(localized: "\(sent) TAC sent privately"), mark: TacitAccount.name) }
                if let coSigner = YourAccountFacts.coSigners.first, let chain = await TacitPocket.chain(coSigner: coSigner) {
                    TacitAccount.shared.applyChain(chain, coSigner: coSigner)
                }
                return
            }
            if let i = leaving.firstIndex(where: { $0.id == ticket.id }) { leaving[i].landed = true; keepLeaving() }
            if let elseTo { PrivatePaid.record(elseTo) }
            step = .collecting
            if await paidOut(to: to, before: before) { await finishOut(tac: Double(units) / 1e8) }
            else if elseTo != nil { waitOnLeader(to: to) }
            else { try await collect(to: to) }
        } catch is CancellationError {
            // **A SIGNATURE NOT GIVEN SAYS SO (user, 2026-12-10: "'hold to
            // send' for tacit didn't fire").** Back at Hold with no word, a
            // co-signer that did not sign read as a hold that never fired.
            step = .failed(String(localized: "Your co-signer didn't sign. Nothing was sent"))
        } catch let stop as Stop {
            step = .failed(stop.words)
            notifyFailed(stop.words)
        } catch {
            step = .failed(TacitAccount.actWords(error))
            notifyFailed(TacitAccount.actWords(error))
        }
    }

    /// **A PROOF HAS AN END (as Make private's):** the
    /// user's phone sat on Proved past two minutes. Past `TacitShield.proveLimit`
    /// the sheet says so and offers Try again; nothing was handed, so nothing
    /// moved. The engine's stages are in the log (`tacitEngine| page | spend`).
    ///
    /// **THE FEE YOU HELD ON IS THE MOST IT TAKES.** The account opening at the
    /// hold reads the quote again, now with what merging your notes costs. A
    /// higher one stops here, on the page to be read, never put in the place
    /// of the one you agreed to; the engine holds each proof to that one too.
    private func proveBounded(to: String, opened: Bool) async throws {
        guard let shown = quote else { throw Stop.feeRose }
        let payTo = self.payTo, units = self.units
        // Just opened, your notes are scanned first; a read under way is
        // waited for in the engine (`settle`). Both are this clock's too.
        // Each merge is a proof of its own and waits for its block.
        let merges = Double(quote?.merge?.steps ?? 0)
        let limit = (opened || TacitAccount.shared.isBusy ? 600 : TacitShield.proveLimit) + merges * TacitShield.proveLimit
        let once = Once()
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            Task { @MainActor in
                do {
                    if opened {
                        let q = payTo == nil ? try await TacitEngine.shared.outQuote(units: units)
                            : try await TacitEngine.shared.payQuote(units: units)
                        self.quote = q
                        guard TacitPermit.holds(q, to: shown) else { throw Stop.feeRose }
                        if let most = q.most.flatMap(TacitEngineWire.tac), Decimal(units) / 100_000_000 > most { throw Stop.moreThanCanGo }
                    }
                    if let payTo { _ = try await TacitEngine.shared.payProve(to: payTo, units: units, fee: shown.fee) }
                    else { _ = try await TacitEngine.shared.outProve(to: to, units: units, fee: shown.fee) }
                    if once.take() { cont.resume() }
                } catch {
                    if once.take() { cont.resume(throwing: error) }
                }
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(limit))
                if once.take() { cont.resume(throwing: Stop.tooLong) }
            }
        }
    }

    @MainActor private final class Once {
        private var taken = false
        func take() -> Bool { if taken { return false }; taken = true; return true }
    }

    /// A move of yours that stopped, said while you are away.
    private func notifyFailed(_ words: String) {
        Task { await Notifications.outcome(.moveFailed, id: "tacit:fail:\(Int(Date().timeIntervalSince1970))",
                                           place: TacitAccount.name, body: words, mark: TacitAccount.name) }
    }

    /// How long Tacit's leader has to pay out before your account does.
    /// It believes a zero read only five minutes after a landing.
    static let payLimit: Double = 8 * 60

    /// **TACIT PAYS IT OUT ITSELF.** Casberi called `withdraw` at
    /// once and lost the race: "Tacit owes nothing to claim yet" over TAC
    /// already in the account. True once the TAC is seen there or the debt
    /// is gone; false when it is still owed and your account should claim.
    private func paidOut(to: String, before: Double?) async -> Bool {
        let tac = Double(units) / 1e8, began = Date()
        var wasOwed = false, owed: Decimal?
        while Date().timeIntervalSince(began) < Self.payLimit {
            owed = await Self.owed(to)
            if let owed, owed > 0 { wasOwed = true } else if owed != nil, wasOwed { return true }
            if let before, let now = await TacitPocket.publicTAC(of: to), now - before >= tac * 0.999 { return true }
            try? await Task.sleep(for: followWait(6))
        }
        // A node that never answered is not a payout (2026-12-14).
        return owed.map { $0 <= 0 } ?? false
    }

    /// Landed on Tacit's chain and not yet paid to someone else's address:
    /// on its way, and watched until Tacit pays it. Never claimed from here.
    private func waitOnLeader(to: String) {
        forgetLeaving(currentID)
        paidTAC = Double(units) / 1e8
        paidPending = true
        handed = false
        step = .done
        watchPayout(to: to)
    }

    /// Told while you are away: yours is public again, theirs was sent.
    private func notifyLanded(_ tac: Double) async {
        await Notifications.outcome(elseTo == nil ? .readyToUse : .moveSent, id: "tacit:out:\(Int(Date().timeIntervalSince1970))",
                                    place: TacitAccount.name,
                                    body: elseTo == nil ? String(localized: "\(TacitAccountRows.amount(tac)) TAC is public again")
                                        : String(localized: "Sent on Ethereum"), mark: TacitAccount.name)
    }

    /// Back in your account: said, and the balances read again.
    private func finishOut(tac: Double) async {
        forgetLeaving(currentID)
        paidTAC = tac
        paidPending = false
        owedWei = 0
        handed = false
        if elseTo == nil { paidAt = .now }
        step = .done
        await notifyLanded(tac)
        await TacitAccount.shared.readPublic()
        if let coSigner = YourAccountFacts.coSigners.first, let chain = await TacitPocket.chain(coSigner: coSigner) {
            TacitAccount.shared.applyChain(chain, coSigner: coSigner)
        }
    }

    /// Pays out what the contract owes `to`, from your Casberi account.
    func collect(to: String) async throws {
        // Never from your account for someone else's address: the claim
        // would put the two on one transaction.
        guard PrivateMove.isYours(to) else { throw Stop.badAddress }
        elseTo = nil
        // Read again here, never trusted from before: a read that failed
        // after the block must not leave "Try again" (a second withdrawal)
        // where Collect belongs.
        // Always a fresh read, never a figure from earlier (which paid out 0).
        owedWei = 0
        for attempt in 0..<3 where owedWei <= 0 {
            if attempt > 0 { try await Task.sleep(for: .seconds(Double(2 * attempt))) }
            await readOwed(to)
        }
        guard owedWei > 0 else { throw Stop.nothingOwed }
        guard let data = Self.withdrawCalldata(to) else { throw Stop.badAddress }
        step = .collecting
        let sent = try await YourAccountChain.privateCalls([(to: TacitChain.blocks, data: data, value: "0")],
                                                           on: YourAccountOp.ethereum,
                                                           reason: String(localized: "Back to public"),
                                                           stage: { _ in })
        if case .dryRun = sent.outcome { throw Stop.nothingOwed }
        paidTAC = NSDecimalNumber(decimal: owedWei / pow(Decimal(10), 18)).doubleValue
        paidAt = .now
        // One claim pays everything owed to the address.
        leaving.removeAll { $0.yours && $0.to.lowercased() == to.lowercased() }
        keepLeaving()
        owedWei = 0
        handed = false
        if case .pending = sent.outcome { paidPending = true } else { paidPending = false }
        step = .done
        if paidPending { watchPayout(to: to) }
        if !paidPending, let paid = paidTAC {
            Task { await Notifications.outcome(.readyToUse, id: "tacit:out:\(Int(Date().timeIntervalSince1970))", place: TacitAccount.name,
                                               body: String(localized: "\(TacitAccountRows.amount(paid)) TAC is public again"),
                                               mark: TacitAccount.name) }
        }
        // Your public TAC at once, then the chain's notes.
        await TacitAccount.shared.readPublic()
        if let coSigner = YourAccountFacts.coSigners.first, let chain = await TacitPocket.chain(coSigner: coSigner) {
            TacitAccount.shared.applyChain(chain, coSigner: coSigner)
        }
    }

    /// **A PENDING PAYOUT IS WATCHED TO ITS END:** Tacit's
    /// contract owes nothing once it lands, so the sheet's "on its way" and
    /// the "public again" notice wait for that, every 15 seconds, ten minutes.
    private func watchPayout(to: String) {
        let paid = paidTAC
        Task { @MainActor [weak self] in
            for _ in 0..<40 {
                try? await Task.sleep(for: followWait(15))
                guard let self, self.paidPending else { return }
                guard let wei = await Self.owed(to), wei <= 0 else { continue }
                self.paidPending = false
                if let paid { await self.notifyLanded(paid) }
                await TacitAccount.shared.readPublic()
                return
            }
        }
    }

    /// Collect alone, for TAC owed from an earlier try.
    func collectOwed() async {
        guard let to = owedTo else { return }
        do { try await collect(to: to) }
        catch let stop as Stop { step = .failed(stop.words) }
        catch { step = .failed(TacitAccount.actWords(error)) }
    }

    /// The leader's receipt, every five seconds, up to half an hour.
    private func land(_ id: String) async throws {
        let began = Date()
        while Date().timeIntervalSince(began) < 30 * 60 {
            try await Task.sleep(for: followWait(5))
            guard let s = try? await TacitEngine.shared.shieldStatus(id: id) else { continue }
            if s.ok, s.status == "landed" { return }
            // Not taken, so nothing is owed: Try again, never Claim.
            if s.status == "refused" { handed = false; forgetLeaving(id); throw Stop.refused }
        }
        throw isToOthers ? Stop.slowElse : Stop.slow
    }

    /// Tacit has it, and it is not yet where it goes: Holdings says so.
    var isOnItsWay: Bool {
        switch step {
        case .landing, .collecting: true
        default: false
        }
    }

    /// A send under way: nothing starts another, nothing resets it.
    var inFlight: Bool {
        switch step {
        case .opening, .proving, .handing, .landing, .collecting: true
        default: false
        }
    }

    /// Done read and closed: the next open starts fresh.
    func finish() {
        step = .idle
        quote = nil
        units = 0
        if isToOthers { handed = false }
    }

    func reset() {
        // **NEVER UNDER A SEND:** opening the page again while
        // the account opened set the amount to nothing, and the send died.
        if inFlight || step == .done { return }
        if isToOthers { handed = false }
        step = .idle
        quote = nil
        units = 0
    }

    #if DEBUG
    /// `-tacitReelSample`: a finished send drawn on a simulator, where no
    /// co-signer can open the account. Nothing is proved, sent or kept.
    static let reelAddress = "tc1" + "8e41c07a3bd95f2e6c1a7d04b9f3528e6d0c7a19b4e25f8d3c60a1e97b2d45f8c1e0a3b76d9f24c58e1b0a7d36c9f2e41b5"
    func sample(tac: Double, payTo: String?) {
        self.payTo = payTo
        units = UInt64(tac * 1e8)
        paidTAC = tac
        paidPending = false
        handed = false
        step = .done
    }
    static func sampleAgain(to: String, tac: Double) { keepAgain(Again(to: to, tac: tac)) }
    #endif

    enum Stop: Error {
        case refused, slow, nothingOwed, badAddress, tooLong, notOpen, moreThanCanGo, feeRose
        /// `slow` for someone else's address: there is nothing for you to claim.
        case slowElse

        var words: String {
            switch self {
            case .refused: return String(localized: "Tacit's chain didn't take it. Your TAC stays private")
            case .slow: return String(localized: "Still waiting on Tacit's chain. Claim it later from here")
            case .nothingOwed: return String(localized: "Tacit owes nothing to claim yet. Claim it later from here")
            case .badAddress: return String(localized: "That isn't an Ethereum address")
            case .tooLong: return String(localized: "Tacit took too long. Your TAC stays private. Try again")
            case .notOpen: return String(localized: "Your Tacit account didn't open. Try again")
            case .moreThanCanGo: return String(localized: "More than can go now. Your TAC stays private")
            case .feeRose: return String(localized: "Tacit's fee rose. Try again for a new quote")
            case .slowElse: return String(localized: "Waiting on Tacit's chain. Tacit pays on landing")
            }
        }
    }
}
