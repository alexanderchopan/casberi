import Foundation

/// **THE TIDE POOL (owner, 2026-12-26: "the pools are really its identity").**
/// Tacit's private pool of trading pairs, held by the same keys as Starfish
/// (`TacitStarfish.key`). Your ETH becomes a share of TAC/ETH or SPX/ETH that
/// earns the pair's swap fees; Ethereum shows it going in and a payment coming
/// out, never what you hold between.
///
/// Joining is one transaction from your account. Leaving sends none: the share
/// is paid to a one-time box whose address is the hash of its terms, and
/// Tacit's relay turns it into ETH for your account. The terms are the only
/// way to that box, so they are kept here before anything leaves and until it
/// has paid.
@MainActor @Observable
final class TacitTide {
    static let shared = TacitTide()

    static let leader = "https://api.tacit.finance/tide"
    /// The pool's contract, where a deposit no block took is got back.
    static let chain = "0x0000000042f1e6b752c846853c337fa0d767004d"

    struct Pool: Identifiable, Equatable {
        let slot: Int
        let name: String
        /// Tacit's contract your ETH goes to, in one transaction.
        let zap: String
        /// Where a withdrawal's box is settled.
        let boxes: String
        var id: Int { slot }
    }
    nonisolated static let pools = [
        Pool(slot: 4, name: "TAC/ETH", zap: "0x00000015260cf6bca2af92b72ea04275a2a1502d", boxes: "0x00000087de4cc3f44d9a8140965636be8b040123"),
        Pool(slot: 1, name: "SPX/ETH", zap: "0x000000cedfcb50ffff83c49061a90233f0f18128", boxes: "0x00000021b7aab53dd3f32950aadc6079bf681a53"),
    ]
    nonisolated static func pool(_ slot: Int) -> Pool? { pools.first { $0.slot == slot } }
    nonisolated static func pool(named name: String) -> Pool? { pools.first { $0.name == name } }

    /// Your share of one pool, by the ETH the pool would pay for it.
    struct Share: Codable, Equatable, Identifiable {
        let slot: Int
        var eth: Double
        var id: Int { slot }
        var name: String { TacitTide.pool(slot)?.name ?? "" }
    }
    struct Reading: Codable, Equatable { let coSigner: String; var held: [Share]; let asOf: Date }

    struct Move: Codable, Equatable, Identifiable {
        enum Kind: String, Codable { case join, leave }
        let id: String
        let kind: Kind
        let slot: Int
        /// The share a join makes, or about what a withdrawal pays, in ETH.
        let eth: Double
        let at: Date
        var reclaim: TacitEngineWire.StarfishReclaim? = nil
        var refused = false
        /// A withdrawal's box, its terms, and the last moment it pays ETH. On a
        /// join: the address it was finished from, where it comes back to.
        var box: String? = nil
        var terms: TacitEngineWire.TideTerms? = nil
        var deadline: Date? = nil
        /// The spend's id at the pool's leader, once it took it.
        var spend: String? = nil
        /// The pool paid the box; the relay's settle is what is left.
        var paidAt: Date? = nil
        var told: Bool? = nil
        /// Still in its box past its last moment: what it pays from then on is
        /// the pool's own token, never called ETH.
        var asToken: Bool? = nil
    }

    private(set) var moves: [Move] = []
    private var kept: Reading?
    private(set) var shows = false
    private static let key = "tacit.tide.v1", movesKey = "tacit.tide.moves.v1", saltKey = "tacit.tide.salt.v1"
    @ObservationIgnored private var watching: Set<String> = []

    private init() {
        kept = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Reading.self, from: $0) }
        moves = UserDefaults.standard.data(forKey: Self.movesKey).flatMap { try? JSONDecoder().decode([Move].self, from: $0) } ?? []
    }

    // MARK: - What you hold

    var reading: Reading? {
        guard shows || !DemoMode.isActive, let kept, TacitAccount.shared.isMine,
              TacitAccount.shared.reading?.coSigner.lowercased() == kept.coSigner else { return nil }
        return kept
    }
    var held: [Share] { reading?.held ?? [] }
    var isCurrent: Bool { reading.map { Date.now.timeIntervalSince($0.asOf) < TacitAccount.countsFor } ?? false }
    func usd(_ share: Share) -> Double? {
        guard isCurrent else { return nil }
        return TacitAccount.shared.ethPrice.map { share.eth * $0 }
    }
    var countedUSD: Double? {
        let priced = held.compactMap(usd)
        return priced.isEmpty ? nil : priced.reduce(0, +)
    }
    /// The moves shown: never on the demo, whose account made none.
    var shownMoves: [Move] { DemoMode.isActive && !shows ? [] : moves }

    var fact: String {
        guard let reading, !isCurrent else { return "Tide Pool" }
        return String(localized: "Tide Pool · read \(reading.asOf.formatted(.dateTime.month(.abbreviated).day()))")
    }

    /// Read with Starfish, by the key that read just used. A pool that does
    /// not answer leaves the last reading, its day beside it.
    func read(root: [UInt8], coSigner: String) async {
        // A read sets the pool's wallet up afresh, dropping a quote on show.
        guard !DemoMode.isActive, !needsEngine, !StarfishReceive.shared.isBusy, !StarfishSwap.shared.busy else { return }
        do {
            let r = try await TacitEngine.shared.tideRead(root: root, owner: YourAccountKey.address)
            let held = r.held.compactMap { s in Self.eth(s.worth).map { Share(slot: s.slot, eth: $0) } }
            guard held.count == r.held.count else { return }
            keep(Reading(coSigner: coSigner.lowercased(), held: held.filter { $0.eth > 0 }, asOf: .now))
            for d in r.waiting ?? [] where !moves.contains(where: { Self.same(d.reclaim, $0.reclaim) }) {
                moves.append(Move(id: "found:" + d.reclaim.body.lowercased(), kind: .join, slot: d.slot, eth: 0,
                                  at: Date(timeIntervalSince1970: d.madeAt), reclaim: d.reclaim))
            }
            // Counted by this reading, or already back: the row goes.
            for m in moves where m.kind == .join && !m.id.hasPrefix("found:") {
                if let s = try? await TacitEngine.shared.tideStatus(id: m.id), s.ok, s.status == "landed" { moves.removeAll { $0.id == m.id } }
            }
            if let waiting = r.waiting {
                moves.removeAll { m in m.id.hasPrefix("found:") && !waiting.contains { Self.same($0.reclaim, m.reclaim) } }
            }
            keepMoves()
            resume()
        } catch {
            NSLog("tacitEngine| tide | read FAILED %@", String(describing: error))
        }
    }

    private static func same(_ a: TacitEngineWire.StarfishReclaim, _ b: TacitEngineWire.StarfishReclaim?) -> Bool {
        b.map { a.body.lowercased().suffix(64) == $0.body.lowercased().suffix(64) && a.amount == $0.amount } ?? false
    }
    private static func eth(_ hex: String) -> Double? { TacitEngineWire.eth(hex).map { NSDecimalNumber(decimal: $0).doubleValue } }

    // MARK: - ETH in

    enum Step: Equatable {
        case idle, signing, quoting
        /// In: what the share is worth. Out: about what arrives, and the least.
        case quoted(eth: Double, least: Double?)
        case proving, sending, sent
        case failed(String)
    }
    private(set) var join: Step = .idle
    private(set) var leave: Step = .idle
    /// All was asked, and one withdrawal carries only part of it.
    private(set) var leavePartial = false
    @ObservationIgnored private var joining: (slot: Int, wei: Decimal, coSigner: String)?
    @ObservationIgnored private var leaving: (quote: TacitEngineWire.TideLeaveQuote, coSigner: String)?

    static func busy(_ s: Step) -> Bool {
        switch s { case .signing, .quoting, .proving, .sending: true; default: false }
    }
    var isBusy: Bool { Self.busy(join) || Self.busy(leave) }
    /// Its quote waits in the engine's page for the hold.
    var needsEngine: Bool {
        if isBusy { return true }
        for s in [join, leave] { if case .quoted = s { return true } }
        return false
    }

    /// Your co-signer opens the account once a sitting, then the pool is
    /// asked what your ETH becomes. Nothing is proved or sent.
    func quoteJoin(slot: Int, amount: String, coSigner: String) async {
        guard !DemoMode.isActive, !isBusy, let owner = YourAccountKey.address, Self.pool(slot) != nil,
              let wei = TacitFarmCheck.wei(amount), let whole = Decimal(string: wei), whole > 0 else { return }
        // One wallet in the engine: a payment being finished has it.
        guard !StarfishReceive.shared.isBusy, !StarfishSwap.shared.busy else { join = .failed(Self.waitWords); return }
        join = .signing
        do {
            let root = try await TacitStarfish.shared.key(coSigner) {}
            join = .quoting
            let q = try await TacitEngine.shared.tideJoinStart(root: root, owner: owner, slot: slot, wei: wei)
            guard let worth = Self.eth(q.worth), worth > 0, Self.wei(q.wei) == whole else {
                throw TacitEngineWire.Failure(name: "BadReply", message: "the quote could not be read")
            }
            joining = (slot, whole, coSigner.lowercased())
            join = .quoted(eth: worth, least: nil)
        } catch is CancellationError {
            join = .idle
        } catch { join = .failed(Self.words(error)) }
    }

    private static func wei(_ hex: String) -> Decimal? { TacitEngineWire.eth(hex).map { $0 * pow(Decimal(10), 18) } }

    /// Hold: proved, handed to the pool's leader, then your account's one
    /// transaction, held to Tacit's contract, the exact ETH and your account
    /// as the one a refused deposit goes back to.
    func sendJoin() async {
        guard case .quoted(let worth, _) = join, let joining, let pool = Self.pool(joining.slot), let owner = YourAccountKey.address else { return }
        join = .proving
        var handed = false
        do {
            let tx = try await TacitEngine.shared.tideJoinGo()
            handed = true
            guard tx.to.lowercased() == pool.zap, let value = Self.wei(tx.value), value == joining.wei, tx.data.count > 10,
                  let id = tx.id, !id.isEmpty, let reclaim = tx.reclaim,
                  reclaim.refund.lowercased().suffix(40) == owner.lowercased().suffix(40) else {
                throw TacitEngineWire.Failure(name: "Unchecked", message: "the deposit is not the one quoted")
            }
            join = .sending
            add(Move(id: id, kind: .join, slot: pool.slot, eth: worth, at: .now, reclaim: reclaim))
            let result: YourAccountChain.Sent
            do {
                result = try await YourAccountChain.privateCalls([(to: tx.to, data: tx.data, value: NSDecimalNumber(decimal: value).stringValue)],
                                                                 on: YourAccountOp.ethereum, reason: String(localized: "Deposit in the Tide Pool"), stage: { _ in })
            } catch let failure as YourAccountChain.Failure where failure.afterSending {
                throw failure
            } catch {
                drop(id)
                throw error
            }
            switch result.outcome {
            case .dryRun:
                drop(id)
                throw TacitEngineWire.Failure(name: "Unchecked", message: "nothing was sent")
            case .landed(let hash, _): await TacitEngine.shared.tideJoinSent(hash: hash ?? "sent", error: nil)
            case .pending: await TacitEngine.shared.tideJoinSent(hash: "sent", error: nil)
            }
            join = .sent
        } catch {
            if handed { await TacitEngine.shared.tideJoinSent(hash: nil, error: String(describing: error)) }
            else { await TacitEngine.shared.tideCancel() }
            join = error is CancellationError ? .idle : .failed(Self.words(error))
        }
        self.joining = nil
    }

    // MARK: - ETH out

    func quoteLeave(slot: Int, percent: Int, coSigner: String) async {
        guard !DemoMode.isActive, !isBusy, let owner = YourAccountKey.address, let pool = Self.pool(slot) else { return }
        guard !StarfishReceive.shared.isBusy, !StarfishSwap.shared.busy else { leave = .failed(Self.waitWords); return }
        leave = .signing
        leavePartial = false
        do {
            let root = try await TacitStarfish.shared.key(coSigner) {}
            leave = .quoting
            let q = try await TacitEngine.shared.tideLeaveStart(root: root, owner: owner, slot: slot, percent: percent,
                                                                k: UserDefaults.standard.integer(forKey: Self.saltKey))
            // Held to your account and to ETH (kind 1), whatever the page said.
            guard q.slot == pool.slot, q.terms.recipient.lowercased() == owner.lowercased(), q.terms.kind == 1,
                  let about = Self.eth(q.about), let least = Self.eth(q.least), least > 0,
                  Decimal(string: q.terms.minOut) == Self.wei(q.least) else {
                throw TacitEngineWire.Failure(name: "Unchecked", message: "the withdrawal is not to your account")
            }
            leaving = (q, coSigner.lowercased())
            leavePartial = q.partial
            leave = .quoted(eth: about, least: least)
        } catch is CancellationError {
            leave = .idle
        } catch { leave = .failed(Self.words(error)) }
    }

    /// Hold: the terms are kept, then the share is proved and handed over.
    func sendLeave() async {
        guard case .quoted(let about, _) = leave, let leaving else { return }
        let q = leaving.quote
        leave = .proving
        // Each number names one box, so it is spent before the box is used.
        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: Self.saltKey) + 1, forKey: Self.saltKey)
        let id = "exit:" + q.box.lowercased()
        var m = Move(id: id, kind: .leave, slot: q.slot, eth: about, at: .now, box: q.box, terms: q.terms, deadline: Date(timeIntervalSince1970: q.deadline))
        moves.append(m)
        keepMoves()
        do {
            let posted = try await TacitEngine.shared.tideLeaveGo()
            m.spend = posted.id.isEmpty ? nil : posted.id
            update(id) { $0.spend = m.spend }
            if var r = kept, let i = r.held.firstIndex(where: { $0.slot == q.slot }), m.spend != nil {
                r.held[i].eth = max(0, r.held[i].eth - about)
                r.held.removeAll { $0.eth < 0.000001 }
                keep(r)
            }
            leave = .sent
            _ = try? await TacitEngine.shared.tideExitHand(slot: q.slot, terms: q.terms)
            watch(id)
        } catch {
            // Refused, or never proved: nothing left, and no box to pay. Cut
            // off mid-way it may have been handed over: its terms stay, the
            // box is watched, and one that never pays is forgotten in time.
            let known = (error as? TacitEngineWire.Failure).map { !["Stopped", "BadReply", "NotReady"].contains($0.name) } ?? false
            if known { drop(id) } else { watch(id) }
            await TacitEngine.shared.tideCancel()
            leave = error is CancellationError ? .idle : .failed(Self.words(error))
        }
        self.leaving = nil
    }

    func dropQuotes() {
        guard !isBusy else { return }
        join = .idle; leave = .idle; leavePartial = false; joining = nil; leaving = nil
        Task { await TacitEngine.shared.tideCancel() }
    }
    func end() {
        guard !isBusy else { return }
        dropQuotes()
        TacitStarfish.shared.stopEngineIfIdle()
    }

    // MARK: - Until it lands

    /// A payment finished from its own address (`StarfishReceive`): kept
    /// before the relay has it, and dropped when the relay says no.
    func keepPaid(id: String, slot: Int, eth: Double, reclaim: TacitEngineWire.StarfishReclaim, from address: String) {
        add(Move(id: id, kind: .join, slot: slot, eth: eth, at: .now, reclaim: reclaim, box: address.lowercased()))
    }
    func dropPaid(_ id: String) { drop(id) }
    /// Nothing was ever finished at `address`: what was handed over is gone.
    func dropPaid(from address: String) {
        moves.removeAll { $0.kind == .join && $0.box == address.lowercased() }
        keepMoves()
    }

    private func add(_ m: Move) {
        moves.removeAll { $0.id == m.id }
        moves.append(m)
        keepMoves()
        watch(m.id)
    }
    private func drop(_ id: String) { moves.removeAll { $0.id == id }; keepMoves() }
    private func update(_ id: String, _ change: (inout Move) -> Void) {
        guard let i = moves.firstIndex(where: { $0.id == id }) else { return }
        change(&moves[i])
        keepMoves()
    }
    private func keepMoves() {
        if let data = try? JSONEncoder().encode(moves) { DefaultsWrite.set(data, forKey: Self.movesKey) }
    }
    /// "0.0492 ETH · $189": a pool's ETH with what it is in dollars, short
    /// enough for one line of the slip. What you get rounds down, never up.
    static func both(_ eth: Double, _ rule: FloatingPointRoundingRule = .down) -> String {
        let places = eth >= 1 ? eth.formatted(.number.precision(.fractionLength(0...3)).rounded(rule: rule))
            : eth.formatted(.number.precision(.significantDigits(1...3)).rounded(rule: rule))
        let usd = TacitAccount.shared.ethPrice.map { eth * $0 }
        return ["\(places) ETH", usd.map { MoveSentence.money($0, whole: $0 >= 10) }].compactMap { $0 }.joined(separator: " · ")
    }
    private func keep(_ r: Reading) {
        kept = r
        if let data = try? JSONEncoder().encode(r) { DefaultsWrite.set(data, forKey: Self.key) }
    }

    /// Every wallet pass, with no key.
    func resume() {
        guard !DemoMode.isActive else { return }
        for m in moves where !m.refused && !m.id.hasPrefix("found:") { watch(m.id) }
    }

    func canReclaim(_ m: Move) -> Bool {
        m.kind == .join && m.reclaim != nil && (m.refused || Date.now.timeIntervalSince(m.at) > 7 * 86_400)
    }
    /// The relay has had an hour since the pool paid the box.
    func canFinish(_ m: Move) -> Bool {
        m.kind == .leave && m.paidAt.map { Date.now.timeIntervalSince($0) > 3600 } ?? false
    }

    func line(_ m: Move) -> String {
        if working == m.id { return m.kind == .join ? String(localized: "Getting it back…") : String(localized: "Finishing…") }
        if canReclaim(m) { return String(localized: "Not taken · Get it back") }
        if canFinish(m) { return String(localized: "Not delivered · Finish it") }
        if m.kind == .join { return String(localized: "On its way to the Tide Pool") }
        return String(localized: "On its way back")
    }

    private func watch(_ id: String) {
        guard watching.insert(id).inserted else { return }
        Task {
            defer { watching.remove(id); TacitStarfish.shared.stopEngineIfIdle() }
            let began = Date()
            while Date().timeIntervalSince(began) < 30 * 60 {
                guard let m = moves.first(where: { $0.id == id }), !m.refused else { return }
                if m.kind == .join ? await lookJoin(m) : await lookLeave(m) { return }
                TacitStarfish.shared.stopEngineIfIdle()
                try? await Task.sleep(for: followWait(20))
            }
        }
    }

    private func lookJoin(_ m: Move) async -> Bool {
        guard let s = try? await TacitEngine.shared.tideStatus(id: m.id) else { return false }
        let name = Self.pool(m.slot)?.name ?? ""
        if s.ok, s.status == "landed" {
            drop(m.id)
            if var r = kept {
                if let i = r.held.firstIndex(where: { $0.slot == m.slot }) { r.held[i].eth += m.eth } else { r.held.append(Share(slot: m.slot, eth: m.eth)) }
                keep(r)
            }
            TacitStarfish.shared.landRow(id: "tide-" + m.id, title: String(localized: "Added \(TacitStarfish.amountText(m.eth, "ETH")) to \(name)"))
            await tell(.moveArrived, m.id, String(localized: "Your \(name) share is in the Tide Pool"))
            return true
        }
        if s.status == "refused" {
            if let r = m.reclaim, let c = try? await TacitEngine.shared.tideReclaimCall(r), !c.held {
                drop(m.id)
                // Back at the address it came from, it is offered again there.
                if m.box == nil { await tell(.moveReturned, "refused:" + m.id, String(localized: "The Tide Pool didn't take your ETH. It was sent back to your account")) }
            } else {
                update(m.id) { $0.refused = true }
                await tell(.needsYou, "refused:" + m.id, String(localized: "The Tide Pool didn't take your ETH. Open Casberi to get it back"))
            }
            return true
        }
        return false
    }

    private func lookLeave(_ m: Move) async -> Bool {
        guard let box = m.box, let terms = m.terms, let me = YourAccountKey.address else { return true }
        if m.paidAt == nil, let id = m.spend, let s = try? await TacitEngine.shared.tideStatus(id: id), s.status == "refused" {
            drop(m.id)
            await tell(.moveFailed, "refused:" + m.id, String(localized: "The Tide Pool didn't take your withdrawal. Your share stayed where it was"))
            return true
        }
        guard let s = try? await TacitEngine.shared.tideExitState(slot: m.slot, box: box, terms: terms, from: me),
              let held = TacitEngineWire.eth(s.held) else { return false }
        if held > 0 {
            if m.paidAt == nil { update(m.id) { $0.paidAt = .now } }
            if m.asToken != true, let d = m.deadline, Date.now > d { update(m.id) { $0.asToken = true } }
            _ = try? await TacitEngine.shared.tideExitHand(slot: m.slot, terms: terms)
            if canFinish(m), m.told != true {
                update(m.id) { $0.told = true }
                await tell(.needsYou, "late:" + m.id, String(localized: "Your Tide Pool withdrawal wasn't delivered. Open Casberi to finish it"))
            }
            return false
        }
        // Empty is either not paid yet or already settled: the relay says
        // which when no look here saw the box paid.
        let settled: Bool
        if m.paidAt != nil { settled = true } else {
            settled = ((try? await TacitEngine.shared.tideExitHand(slot: m.slot, terms: terms))?.state).map { $0 == "mined" } ?? false
        }
        if settled {
            drop(m.id)
            if m.asToken == true {
                await tell(.moveArrived, m.id, Self.tokenWords(m))
                return true
            }
            let amount = TacitStarfish.amountText(m.eth, "ETH")
            TacitStarfish.shared.landRow(id: "tide-" + m.id, title: String(localized: "Took about \(amount) out of the Tide Pool"))
            await tell(.moveArrived, m.id, String(localized: "About \(amount) is back in your account"))
            return true
        }
        // One nobody took is forgotten two weeks past its last moment.
        if let d = m.deadline, Date.now.timeIntervalSince(d) > 14 * 86_400 { drop(m.id); return true }
        return false
    }

    /// Its title is what happened: a deposit landing or stuck was once said
    /// as "Sent privately".
    private func tell(_ kind: NotifyKind, _ id: String, _ body: String) async {
        await Notifications.outcome(kind, id: "tide:" + id, place: "Tide Pool", body: body, mark: TacitAccount.name)
    }

    private(set) var working: String?
    private(set) var workWords: String?

    /// The row's own act: a deposit no block took comes back, or a withdrawal
    /// the relay left is settled by your account. Both are run against
    /// Ethereum first and signed with Face ID.
    func act(_ m: Move) async {
        guard working == nil, let me = YourAccountKey.address else { return }
        working = m.id
        workWords = nil
        defer { working = nil; TacitStarfish.shared.stopEngineIfIdle() }
        do {
            let call: (to: String, data: String), reason: String
            if m.kind == .join, let r = m.reclaim {
                let c = try await TacitEngine.shared.tideReclaimCall(r)
                guard c.held else { drop(m.id); workWords = String(localized: "It is no longer waiting. Read Tacit again"); return }
                guard c.to.lowercased() == Self.chain else { throw TacitEngineWire.Failure(name: "Unchecked", message: "not the pool's contract") }
                call = (c.to, c.data); reason = String(localized: "Get back from the Tide Pool")
            } else if let box = m.box, let terms = m.terms, let pool = Self.pool(m.slot) {
                let s = try await TacitEngine.shared.tideExitState(slot: m.slot, box: box, terms: terms, from: me)
                guard s.to.lowercased() == pool.boxes, terms.recipient.lowercased() == me.lowercased() else { throw TacitEngineWire.Failure(name: "Unchecked", message: "not to your account") }
                guard s.can else { workWords = String(localized: "The price moved past this withdrawal's limit. Try again later"); return }
                call = (s.to, s.data); reason = String(localized: "Finish the Tide Pool withdrawal")
            } else { return }
            let result = try await YourAccountChain.privateCalls([(to: call.to, data: call.data, value: "0")], on: YourAccountOp.ethereum, reason: reason, stage: { _ in })
            if case .dryRun = result.outcome { throw TacitEngineWire.Failure(name: "Unchecked", message: "nothing was sent") }
            if m.kind == .leave, let d = m.deadline, Date.now > d { await tell(.moveArrived, m.id, Self.tokenWords(m)) }
            drop(m.id)
        } catch is CancellationError {
        } catch { workWords = Self.words(error) }
    }

    static var waitWords: String { String(localized: "Wait for your last Tide Pool move to land") }

    private static func tokenWords(_ m: Move) -> String {
        String(localized: "Your withdrawal landed late, so it came as the \(pool(m.slot)?.name ?? "") pool token")
    }

    static func words(_ error: Error) -> String {
        if let f = error as? TacitEngineWire.Failure {
            switch f.name {
            case "Unchecked": return String(localized: "This could not be checked, so nothing was sent")
            case "NoRelay": return String(localized: "Tacit isn't taking withdrawals right now")
            case "TooSmall": return String(localized: "Too small to withdraw on its own")
            default: break
            }
            if f.message.contains("too little to deposit") || f.message.contains("too small for the") { return String(localized: "Add more than the fee") }
            if f.message.contains("still landing") { return waitWords }
        }
        return TacitStarfish.depositWords(error)
    }

    func forget() {
        // A withdrawal's terms are the only way to its box, and it pays your
        // account whether or not Tacit is still added: kept until it has.
        moves.removeAll { $0.kind != .leave }
        keepMoves()
        kept = nil; join = .idle; leave = .idle
        UserDefaults.standard.removeObject(forKey: Self.key)
    }

    #if DEBUG
    /// `-tacitSample starfish`: a share beside its sample coins; `-tideOpen
    /// in|out` raises its pages, `-tideAmount` draws them quoted.
    func sample(coSigner: String) {
        shows = true
        kept = Reading(coSigner: coSigner, held: [Share(slot: 4, eth: 0.0495)], asOf: .now)
        moves = UserDefaults.standard.bool(forKey: "tideStuck")
            ? [Move(id: "s-late", kind: .leave, slot: 1, eth: 0.02, at: .now.addingTimeInterval(-9000), paidAt: .now.addingTimeInterval(-7200))] : []
    }
    func sampleQuote(join amount: Double) { join = .quoted(eth: amount * 0.989, least: nil) }
    func sampleQuote(leave amount: Double) { leave = .quoted(eth: amount * 0.994, least: amount * 0.984) }
    #endif
}
