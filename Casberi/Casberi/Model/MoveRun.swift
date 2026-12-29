import Foundation
import LocalAuthentication
import SwiftData

/// **A PUBLIC SEND, SWAP OR SWEEP, FROM FACE ID ON.** What rides the
/// operation, what Round-ups holds after it, and what is written down once it
/// went. It lived inside Move's screen, among its words and motion, where a
/// change to one could quietly break the other. The screen asks for a run,
/// draws its stages and writes its receipt; it keeps no money rules.
@MainActor
struct MoveRun {
    typealias Chain = YourAccountChain
    typealias Op = YourAccountOp
    enum Verb { case send, swap, sweep }

    let batch: [Chain.Item]
    let network: Op.Network
    let account: String
    /// What Face ID says, and Round-ups' ledger keeps.
    let reason: String
    let verb: Verb
    let roundUp: RoundUpsPot.Step?
    /// Whether this operation can carry the change.
    let carries: Bool
    let leavingUSD: Double
    let feeUSD: Double
    /// Home's balance at the tap, which the send is measured from.
    let homeAtTap: Double?

    /// What Round-ups did with it, for the receipt.
    struct RoundUpsDid {
        let step: RoundUpsPot.Step
        var setAside = false
        var moved: String?
        /// A first move's first half: on its way to Ethereum, not private yet.
        var crossed: String?
        var stayed: String?
        /// What starts moving once this has landed (`followWithRoundUps`).
        var moving: String?
    }

    struct Result {
        let done: Chain.Transacted
        let followed: Chain.Followed
        let roundUps: RoundUpsDid?
    }

    /// The dollars this takes from the account itself, beside which
    /// Round-ups' move finds Across's fee.
    var dollarsLeaving: String { Self.leaving(batch, Op.dollar(on: network)) }

    /// What leaves for somebody else, priced at the tap: Home's figure drops
    /// by it, with the fee, as the send lands (`OwnSendPending`). A send to an
    /// address of yours stays in the balance and is not counted.
    static func leavingUSD(_ batch: [Chain.Item], price: (Op.Payment) -> Double?) -> Double {
        let yours = Set(WalletStore.shared.addresses.map { $0.address.lowercased() })
        return batch.reduce(0) { sum, item in
            guard case .send(let p) = item, !YourAccountDemo.isYours(p.to), !yours.contains(p.to.lowercased()),
                  let price = price(p) else { return sum }
            return sum + Op.dollars(p.amount, decimals: p.token.decimals, price: price)
        }
    }

    /// This operation as `PublicPending` keeps it; nil before it has an id.
    private func pending(_ followed: Chain.Followed, started: Date?, tags: [(address: String, tag: String)] = []) -> PublicPending.Op? {
        guard let id = followed.id, !YourAccountDemo.isDemo(account) else { return nil }
        return .init(id: id, chainId: network.chainId, account: account,
                     nonceKey: SafeABI.hex(followed.nonceKey), nonce: followed.nonce, at: Date(),
                     swap: verb != .send, usd: leavingUSD + feeUSD,
                     feeOnly: leavingUSD <= 0, before: homeAtTap,
                     started: started, tags: tags.isEmpty ? nil : tags.map { [$0.address, $0.tag] })
    }

    private func hold(_ followed: Chain.Followed, started: Date?) {
        guard let op = pending(followed, started: started, tags: MoveSentence.paidTags(batch)) else { return }
        PublicPending.shared.hold(op)
    }

    /// Signs and sends it, with what rides it, and settles Round-ups.
    /// `started` is the capsule's run, for one whose end is not known.
    func go(unlock: FaceIDAhead<LAContext>?, tripLog: IngestSupport.TripLog, context: ModelContext?, started: Date?,
            said: @escaping @Sendable (String) async -> Void,
            stage: @escaping @Sendable (Chain.Stage) async -> Void) async throws -> Result {
        let net = network
        // Two operations at once on Base would take one nonce: a Round-ups
        // move already being sent there is given a moment to land, and one
        // still proving waits for this.
        let onBase = net.chainId == RoundUpsPot.home
        if onBase { await RoundUpsPot.letMoveLand() }
        if onBase { RoundUpsPot.paying += 1 }
        defer { if onBase { RoundUpsPot.paying -= 1 } }
        // The pool's minimum decides the move; unread this launch, it
        // is read before the send is written.
        var roundUp = roundUp
        if let r = roundUp, RoundUpsFirstMove.shared.crossing == nil, RoundUpsFirstMove.minimum == nil {
            await Chain.deadline(RoundUpsPot.wait) { await PrivateMoneyStore.shared.readYield(including: .ethereum) } late: {}
            roundUp = RoundUpsPot.step(change: r.change, owed: RoundUpsPot.owed, pot: RoundUpsPot.shownPot,
                                       moveAt: RoundUpsPot.moveAt(poolMinimum: RoundUpsFirstMove.minimum),
                                       joins: r.joins)
        }
        // **THE CHANGE RIDES THIS OPERATION, THE MOVE FOLLOWS IT.** On
        // Base the change is set aside; from Ethereum or Robinhood it is
        // carried to Round-ups on Base. One list, simulated with the send:
        // one that does not check out is dropped, never the send, and the
        // change is owed to the next one. The move itself needs a private
        // proof, 30 to 60 s from cold, which no payment waits for: it goes
        // after this lands, in its own time. Only where Base asks for the
        // co-signer does it ride here, since this phone cannot sign it alone.
        var together = false
        if roundUp?.moves == true, onBase {
            together = ((try? await Chain.knownThreshold(net, account)) ?? 1) >= 2
        }
        var ride: RoundUpsPot.Calls = []
        var setAside = false
        var move: RoundUpsPot.Move?
        // A move that was said and did not happen says why.
        var stayed: String?
        if let roundUp {
            if roundUp.moves, together, !RoundUpsPot.moving {
                do {
                    let m = try await RoundUpsPot.moveInTime(account: account, adding: roundUp.joins ? roundUp.carry : "0",
                                                             leaving: dollarsLeaving)
                    move = m
                    ride += m.calls
                    // The change went with it: nothing is left to set aside.
                    setAside = roundUp.joins
                } catch {
                    stayed = RoundUpsPot.why(error)
                    NSLog("roundUps| move waits | %@", String(describing: error))
                }
            }
            if carries, !setAside,
               let calls = await Chain.deadline(RoundUpsPot.wait, { await RoundUpsPot.setAside(roundUp.carry, on: net, account: account) }, late: { nil }) {
                ride += calls
                setAside = true
            }
        }
        // The operation is followed by its own id, so one still on its way
        // can be told landed or failed later.
        let followed = Chain.Followed()
        // Written down as it is handed over: an app closed while it is out
        // left no trace of it (`PublicPending.hold`).
        let handing: @Sendable (Chain.Stage) async -> Void = { s in
            if s == .sending { await self.hold(followed, started: started) }
            await stage(s)
        }
        let done: Chain.Transacted
        do {
            done = try await IngestSupport.$tripLog.withValue(tripLog) {
                try await Chain.$following.withValue(followed) {
                    try await YourAccountKey.$ahead.withValue(unlock) {
                        try await Self.spend(batch, on: net, account: account, roundUp: nil, ride: ride, reason: reason,
                                             said: said, stage: handing)
                    }
                }
            }
        } catch {
            // A final refusal moved nothing. Any other end past the hand-off
            // may still land, so it is asked about until the chain says.
            if let failure = error as? Chain.Failure, !failure.afterSending {
                if let id = followed.id { PublicPending.shared.letGo(id) }
            } else if let op = pending(followed, started: started, tags: MoveSentence.paidTags(batch)) {
                PublicPending.shared.add(op)
            }
            throw error
        }
        if case .landed = done.sent.outcome, let id = followed.id { PublicPending.shared.letGo(id) }
        // **WHAT ROUND-UPS HOLDS, ONCE THE SEND HAS GONE.** Landed or
        // on its way, a ride counts as made (a pending one keeps its
        // note through `PrivatePending`); Round-ups is held to the
        // chain at its next read (`RoundUpsPot.healed`).
        var moved: String?
        // A first move's first half: on its way to Ethereum, not private yet.
        var crossed: String?
        var rodeAside = false
        var moving: String?
        if let roundUp {
            let rode = done.rode && !ride.isEmpty
            rodeAside = rode && setAside
            switch done.sent.outcome {
            case .landed, .pending:
                let made = rode ? move : nil
                let after = RoundUpsPot.after(roundUp, pot: RoundUpsPot.pot, setAside: rodeAside, moved: made?.moved)
                RoundUpsPot.pot = after.pot
                RoundUpsPot.owed = after.owed
                // Where Round-ups came from (the Round-ups page): this
                // send's change, less what a move took with it.
                if move != nil, made == nil { stayed = String(localized: "It did not pass its check on Base") }
                RoundUpsLedger.add(words: reason, change: RoundUpsPot.dollars(roundUp.change),
                                   to: Self.roundUpsTo(batch).to, amount: Self.roundUpsTo(batch).amount)
                if let made, made.first == nil {
                    RoundUpsLedger.moved(leaving: RoundUpsPot.dollars(RoundUpsPot.sum(after.pot, after.owed)))
                }
                if rodeAside, net.chainId != RoundUpsPot.home { RoundUpsPot.carriedAt = Date() }
                if let made {
                    if let first = made.first {
                        RoundUpsFirstMove.shared.began(first)
                        crossed = made.moved
                    } else {
                        moved = made.moved
                        RoundUpsPot.savedUnseen = made.moved
                    }
                    // The pool's minimum, read again for the next move's threshold.
                    Task { await PrivateMoneyStore.shared.readYield(including: .ethereum) }
                    Self.keepRoundUpsMove(made, outcome: done.sent.outcome, followed: followed, chainId: net.chainId,
                                          account: account, context: context)
                }
            case .dryRun:
                break
            }
            // **THE MOVE, ONCE THIS HAS LANDED:** its own operation on Base,
            // under this send's Face ID. On Base the change is in Round-ups
            // by now and counts; from another network it is still crossing.
            let due = onBase ? !together && RoundUpsPot.due(pot: RoundUpsPot.pot, moveAt: RoundUpsPot.moveAt(poolMinimum: RoundUpsFirstMove.minimum))
                : roundUp.moves
            if due, roundUp.moves, !RoundUpsPot.moving, case .landed = done.sent.outcome {
                moving = RoundUpsPot.difference(RoundUpsPot.pot, rodeAside && !onBase ? roundUp.carry : "0")
                followWithRoundUps(unlock: unlock, crossing: rodeAside && !onBase ? roundUp.carry : "0", context: context)
            }
            if moved != nil || crossed != nil { RoundUpsPot.stayed = nil } else if let stayed { RoundUpsPot.stayed = stayed }
            SpendingReading.shared.rereadRoundUps()
        }
        guard let roundUp else { return Result(done: done, followed: followed, roundUps: nil) }
        return Result(done: done, followed: followed,
                      roundUps: .init(step: roundUp, setAside: rodeAside, moved: moved, crossed: crossed, stayed: stayed, moving: moving))
    }

    /// **ROUND-UPS' MOVE, AFTER THE PAYMENT AND NEVER IN ITS WAY.** It opened
    /// Privacy Pools inside the payment's ten seconds, which it could not do,
    /// so it was given up every time. Here the payment is done and said, and
    /// the proof takes what it needs. The tap's Face ID signs it (one more
    /// hand on it), so the context is let go here, not by the page. Refused or
    /// unpaid for, Round-ups stays, earning, and the next send tries again.
    private func followWithRoundUps(unlock: FaceIDAhead<LAContext>?, crossing: String, context: ModelContext?) {
        Self.moveRoundUps(account: account, unlock: unlock, crossing: crossing, context: context)
    }

    /// How a move of Round-ups ended, for the page that asked for one.
    enum RoundUpsEnd: Equatable {
        /// In Privacy Pools, or not seen to land yet.
        case went(seen: Bool)
        /// A first move's first half: one more Face ID finishes it.
        case crossing
        case stayed(String)
        /// A rehearsal: nothing was sent.
        case dryRun
    }

    /// The move as its own operation on Base: after a payment, or asked for
    /// on Round-ups' page. Lets go of `unlock` when it ends.
    @discardableResult
    static func moveRoundUps(account: String, unlock: FaceIDAhead<LAContext>?, crossing: String,
                             context: ModelContext?) -> Task<RoundUpsEnd, Never> {
        RoundUpsPot.moving = true
        return Task {
            let keeps = MoveKeepsGoing("Round-ups")
            defer {
                keeps.end()
                RoundUpsPot.moving = false
                unlock?.context.invalidate()
                SpendingReading.shared.rereadRoundUps()
            }
            do {
                let alone = try await YourAccountKey.$ahead.withValue(unlock?.again()) {
                    try await RoundUpsPot.moveAlone(account: account, crossing: crossing,
                                                    reason: String(localized: "Move Round-ups to Privacy Pools"))
                }
                if case .dryRun = alone.sent.outcome { return .dryRun }
                RoundUpsPot.pot = RoundUpsPot.after(RoundUpsPot.Step(change: "0", carry: "0", moves: true),
                                                    pot: RoundUpsPot.pot, setAside: false, moved: alone.move.moved).pot
                RoundUpsPot.stayed = nil
                if let first = alone.move.first {
                    RoundUpsFirstMove.shared.began(first)
                } else {
                    RoundUpsLedger.moved(leaving: RoundUpsPot.dollars(RoundUpsPot.sum(RoundUpsPot.pot, RoundUpsPot.owed)))
                    RoundUpsPot.savedUnseen = alone.move.moved
                }
                Self.keepRoundUpsMove(alone.move, outcome: alone.sent.outcome, followed: alone.followed,
                                      chainId: RoundUpsPot.home, account: account, context: context)
                await PrivateMoneyStore.shared.readYield(including: .ethereum)
                if alone.move.first != nil { return .crossing }
                if case .landed = alone.sent.outcome { return .went(seen: true) }
                return .went(seen: false)
            } catch {
                let stayed = RoundUpsPot.why(error)
                RoundUpsPot.stayed = stayed
                NSLog("roundUps| move waits | %@", String(describing: error))
                return .stayed(stayed)
            }
        }
    }

    /// Written down once it went, whatever became of the sheet. `started` is
    /// the capsule's run, for one not seen yet.
    func record(_ result: Result, id thisSend: UUID, started: Date?) {
        let sent = result.done.sent, net = network
        let sweeping = verb == .sweep
        // The balance follows the move, not the next pass (2026-12-08).
        if case .landed(let tx, _) = sent.outcome, !YourAccountDemo.isDemo(account) {
            WalletIngest.readAgainAfterOwnMove(account: account, tx: tx)
            // A swap or a sweep leaves only its fee (spec G, 2026-12-09).
            OwnSendPendingStore.shared.sent(usd: leavingUSD + feeUSD, feeOnly: leavingUSD <= 0, before: homeAtTap)
            // Said only if you left while it was on its way.
            let kind: NotifyKind = verb == .swap ? .moveSwappedPublic : .moveSentPublic
            let id = "public:" + thisSend.uuidString
            let body = String(localized: "On \(net.name)")
            Task { await Notifications.outcome(kind, id: id, place: String(localized: "Your account"), body: body) }
        }
        // **TAKEN, NOT YET SEEN (improve spec 2026-12-10, item 1):** kept
        // and followed by `PublicPending`, not by the page, and told
        // landed or failed when the chain says; never stamped Sent.
        if case .pending = sent.outcome, let op = pending(result.followed, started: started) {
            PublicPending.shared.add(op)
        }
        // Who Send sent to leads To next time: a send taken,
        // never a dry run, a sweep or the demo's.
        if verb == .send, !sweeping, sent.outcome != .dryRun, !YourAccountDemo.isDemo(account) {
            MoveSentence.RecentTo.remember(batch, account: account)
            MoveSentence.Again.remember(batch, account: account)
            // Who each one-time address was for, so Activity names
            // the person and not "zk.money".
            ZkMoney.notePaid(MoveSentence.paidTags(batch))
        }
    }

    /// A single send's recipient, or a swap's token, and the amount, for
    /// Round-ups' row; nil for a batch.
    static func roundUpsTo(_ batch: [Chain.Item]) -> (to: String?, amount: String?) {
        guard batch.count == 1 else { return (nil, nil) }
        // The pair, as Activity names a swap: the whole sentence was cut mid-word.
        if case .swap(let x)? = batch.first {
            return ("\(x.sell.symbol) → \(x.buy.symbol)", "\(Op.spoken(x.amount, decimals: x.sell.decimals)) \(x.sell.symbol)")
        }
        guard case .send(let p)? = batch.first else { return (nil, nil) }
        return (p.toName ?? YourAccount.short(p.to),
                "\(Op.spoken(p.amount, decimals: p.token.decimals)) \(p.token.symbol)")
    }

    /// Signs the batch with Face ID; where the account needs both keys,
    /// `operate` asks the co-signer itself. The spend limit's
    /// session key is deleted.
    static func spend(_ batch: [Chain.Item], on net: Op.Network, account: String, roundUp: Chain.RoundUpBuy?,
                      ride: [(to: String, data: String, value: String)] = [],
                      reason: String, said: @escaping @Sendable (String) async -> Void,
                      stage: @escaping @Sendable (Chain.Stage) async -> Void) async throws -> Chain.Transacted {
        try await Chain.transact(batch, reason: reason, roundUp: roundUp, ride: ride, stage: stage)
    }

    /// What this operation's own sends and swaps take of `token`, so a
    /// round-up's ride knows what is left of it.
    static func leaving(_ batch: [Chain.Item], _ token: Op.Token) -> String {
        batch.reduce("0") { sum, item in
            switch item {
            case .send(let p) where p.token == token: Op.sum(sum, p.amount)
            case .swap(let s) where s.sell == token: Op.sum(sum, s.amount)
            default: sum
            }
        }
    }

    /// Round-ups that rode a landed operation: the note kept
    /// waiting for approval, its Activity row with no verb.
    /// Kept whether or not the transaction is named (finding 2): a ride that
    /// landed with only the nonce moved, or one still on its way, is kept by
    /// its commitment; the row lands once a hash is known (`PrivatePending`).
    @MainActor
    static func landPrivateRoundUps(_ ride: PrivateOnEthereum.Ride, tx: String?, context: ModelContext?) {
        let n = ride.keep
        PrivateMoneyStore.shared.add(.init(commitment: n.commitment, label: n.label, labelHash: n.labelHash, symbol: n.symbol,
                                           amount: n.amount, decimals: n.decimals, chainId: n.chainId, tx: tx ?? "", at: Date(),
                                           status: .waiting, root: n.root, share: n.share, until: n.until, from: n.from))
        if let tx, let context {
            PrivateActivity.land(hash: tx, title: PrivateMoney.roundUpsTitle(figure: ride.figure), chainId: n.chainId, context: context)
        }
        #if DEBUG
        NSLog("roundUpsPrivate| moved | %@ | %@", tx ?? "not yet seen", ride.figure)
        #endif
    }

    /// A Round-ups move that went: its note kept waiting for
    /// approval and its Activity row, as round-ups always landed;
    /// one still on its way is followed by its operation's id, and its note
    /// kept by its commitment until the pool shows it (finding 2).
    @MainActor
    static func keepRoundUpsMove(_ move: RoundUpsPot.Move, outcome: Chain.Sent.Outcome, followed: Chain.Followed, chainId: Int,
                                 account: String, context: ModelContext?) {
        // A first move has no note yet: its second half makes it.
        guard let ride = move.ride else { return }
        switch outcome {
        case .landed(let tx, _):
            landPrivateRoundUps(ride, tx: tx, context: context)
        case .pending:
            landPrivateRoundUps(ride, tx: nil, context: nil)
            guard let id = followed.id else { return }
            PrivatePending.shared.add(.init(id: id, chainId: chainId, account: account, nonceKey: SafeABI.hex(followed.nonceKey),
                                            nonce: followed.nonce, at: Date(), commitment: ride.keep.commitment,
                                            title: PrivateMoney.roundUpsTitle(figure: ride.figure),
                                            reserved: nil, toPrivate: true))
        case .dryRun:
            break
        }
    }
}
