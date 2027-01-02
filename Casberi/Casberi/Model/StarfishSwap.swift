import Foundation
import Observation

/// A SWAP INSIDE STARFISH: ETH, DAI and wstETH for each other.
///
/// Tacit's own private swap. The token you hold leaves for a one-time address
/// only this swap's terms can open, Tacit's relay runs one Uniswap trade from
/// it, and what was bought waits at an address of your Starfish keys, finished
/// into Starfish as any paid address is (`StarfishReceive`). Your account
/// signs and sends nothing. Ethereum shows that someone swapped this much,
/// never who.
///
/// **IT OUTLIVES THE APP.** Its terms are kept before anything leaves, and are
/// all it takes to follow it with no key. Out of time, or past its least, the
/// token that left comes back to another address of yours. The keys alone find
/// both on a new phone (`find`).
///
/// **ONE HOLD, WHERE TACIT'S RELAY BRINGS IT IN.** The keys are never written
/// down, so right after the hold, while they are open, deposits of the swap's
/// own address are proved ahead and handed to the relay (`starfishSwapAhead`),
/// good for nothing else. It sends the one that fits once the trade has run.
/// Where the relay takes none, or brings nothing in for a quarter of an hour,
/// what came waits for your co-signer: you are told, and finish it.
@MainActor
@Observable
final class StarfishSwap {

    static let shared = StarfishSwap()
    private init() {}

    /// Tacit's calls router, the only contract a swap is ever sent back from.
    nonisolated static let router = "0x000000000001d6c63b3b5a3013ab50215c407afb"
    nonisolated static let tokens = ["ETH", "DAI", "wstETH"]
    nonisolated static func offers(_ symbol: String) -> Bool { tokens.contains(symbol) }
    nonisolated static func buys(_ symbol: String) -> [String] { offers(symbol) ? tokens.filter { $0 != symbol } : [] }

    /// The engine's range for a swap's own addresses.
    nonisolated static func isBox(_ n: Int?) -> Bool { n.map { $0 >= 0x5357_0000 && $0 < 0x5358_0000 } ?? false }

    /// What a swap's row carries: enough to follow it with no key.
    struct Leg: Codable, Equatable {
        /// The token bought.
        let buys: String
        let n: Int
        let toBox: String
        let fromBox: String
        let deadline: Date
        /// The engine's own terms, handed back to it as they came.
        let record: String
        /// The spend's id at Starfish's leader, once it answered.
        var exit: String? = nil
        /// The token sold is out of Starfish, and out of the balance shown.
        var left = false
        /// What it sells, with no fee: `amount` on the row has Starfish's.
        var sold: Double? = nil
        /// Its time ran out with the money still at its one-time address.
        var lateAt: Date? = nil
        /// Your account asked for it back then.
        var askedAt: Date? = nil
        /// Tacit's relay holds a deposit proved ahead for what it buys, and
        /// one for what it sells should that come back.
        var ahead: Bool? = nil
        var aheadBack: Bool? = nil
        /// Seen at its address then, and how much: the relay's to bring in.
        var arrivedAt: Date? = nil
        var got: Double? = nil
    }

    /// How long what arrived is left to the relay before you are asked.
    nonisolated static let relayBrings: TimeInterval = 15 * 60

    // MARK: - The page

    enum Step: Equatable {
        case ready, quoting, signing, proving, sending, done
        case failed(String)
    }

    struct Quote: Equatable {
        /// What reaches Starfish about now, and at the least, once its fees
        /// are paid, in the token bought.
        let gets: Double
        let atLeast: Double
        /// The most the relay takes, to run it and to bring it in, and the
        /// most Starfish takes, out and in: each in its own token.
        let runs: Double, brings: Double
        let feeOut: Double, feeIn: Double
        /// How far under the market it pays; nil with no price to check by.
        let under: Double?
        /// Why it can't be held to.
        let refused: String?
        /// Tacit's relay brings it into Starfish: no second hold.
        var brought = false
        /// The ceilings, as the engine takes them.
        fileprivate let least: String, maxFee: UInt64, maxBounty: String
        /// The most the relay is paid to bring each side in, base units.
        fileprivate var maxTip = "0", maxTipBack = "0"
    }

    private(set) var step: Step = .ready
    private(set) var quote: Quote?
    private(set) var from: String?
    private(set) var to: String?
    private(set) var amount = ""
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var looking = 0
    /// Closes the page once your co-signer has answered; nil where it stays.
    @ObservationIgnored var onAway: (() -> Void)?

    var busy: Bool {
        switch step {
        case .signing, .proving, .sending: true
        default: false
        }
    }

    var needsEngine: Bool { busy || step == .quoting || looking > 0 }

    static var waitWords: String { String(localized: "Starfish is finishing another move. Try again in a minute") }

    var pair: String { "\(from ?? "") → \(to ?? "")" }

    func shows(from: String, to: String?, amount: String) -> Bool { self.from == from && self.to == to && self.amount == amount }

    func reset() {
        guard !busy else { return }
        turn += 1
        step = .ready
        quote = nil
    }

    nonisolated static func units(_ amount: String) -> UInt64? {
        guard let v = Double(amount.replacingOccurrences(of: ",", with: ".")), v > 0 else { return nil }
        return UInt64(exactly: (v * 1e8).rounded(.down)).flatMap { $0 > 0 ? $0 : nil }
    }

    private static func token(_ hex: String) -> Double? { TacitEngineWire.eth(hex).map { NSDecimalNumber(decimal: $0).doubleValue } }

    /// `hex`'s amount times `by`, in base units, rounded up.
    private static func wei(_ hex: String, by: String) -> String? {
        guard let v = TacitEngineWire.eth(hex), let by = Decimal(string: by) else { return nil }
        var raw = v * pow(Decimal(10), 18) * by, whole = Decimal()
        NSDecimalRound(&whole, &raw, 0, .up)
        return NSDecimalNumber(decimal: whole).stringValue
    }

    /// Priced with no key and nothing signed. Everything it shows is what the
    /// hold is held to: a price 1% lower, or a dearer relay, asks again.
    func quote(from: String, to: String, amount: String) async {
        guard !busy, Self.buys(from).contains(to), let a = TacitStarfish.assets[from], let b = TacitStarfish.assets[to],
              let units = Self.units(amount) else { return }
        turn += 1
        let mine = turn
        self.from = from; self.to = to; self.amount = amount
        quote = nil
        #if DEBUG
        if DemoMode.isActive { sampleQuote(from, to, Double(units) / 1e8); return }
        #endif
        guard !DemoMode.isActive else { return }
        guard !Self.otherBusy else { step = .failed(Self.waitWords); return }
        step = .quoting
        let starfish = TacitStarfish.shared
        await starfish.readTerms()
        do {
            let q = try await TacitEngine.shared.starfishSwapQuote(from: a, to: b, units: units)
            guard mine == turn, !busy else { return }
            guard let terms = starfish.terms, let feeOut = terms.spend[from], let feeIn = terms.fee[to],
                  let gets = Self.token(q.gets), let floor = Self.token(q.floor), let runs = Self.token(q.bounty), let tip = Self.token(q.tip),
                  let least = Self.wei(q.gets, by: "0.99"), let maxBounty = Self.wei(q.bounty, by: "1.5") else {
                throw TacitEngineWire.Failure(name: "BadReply", message: "the figures could not be read")
            }
            let sold = Double(units) / 1e8, most = feeOut * 1.25
            let under = Self.under(sold: sold - runs, from: from, gets: gets, to: to)
            let refused: String? = if q.small {
                String(localized: "Too little to swap: its fees would take most of it")
            } else if sold + most > starfish.held(from) + 1e-9 {
                String(localized: "Leave room for the \(TacitStarfish.amountText(most, from)) fee")
            } else if let room = terms.room[to], gets > room {
                room < 0.000_01 ? String(localized: "Starfish is full for \(to) right now")
                    : String(localized: "Starfish has room for \(TacitStarfish.amountText(room, to)) right now")
            } else if q.thin || (under ?? 0) > SwapPriceCheck.refusesPast {
                String(localized: "The price is too far under the market. Try a smaller amount")
            } else { nil }
            // The relay's tip and Starfish's fee come out of what was bought,
            // each at the most the finish may take (`StarfishReceive`).
            quote = Quote(gets: max(0, gets - tip - feeIn), atLeast: max(0, floor * 0.99 - tip * 1.5 - feeIn * 1.25),
                          runs: runs * 1.5, brings: tip * 1.5, feeOut: most, feeIn: feeIn * 1.25, under: under, refused: refused,
                          brought: q.brings == true,
                          least: least, maxFee: UInt64((most * 1e8).rounded(.up)), maxBounty: maxBounty,
                          maxTip: Self.wei(q.tip, by: "1.5") ?? "0", maxTipBack: Self.wei(q.tipBack, by: "1.5") ?? "0")
            step = .ready
        } catch is CancellationError {
            if mine == turn { step = .ready }
        } catch {
            if mine == turn, !busy { step = .failed(Self.words(error)) }
        }
        starfish.stopEngineIfIdle()
    }

    private static func under(sold: Double, from: String, gets: Double, to: String) -> Double? {
        guard sold > 0, let a = TacitStarfish.price(from), let b = TacitStarfish.price(to), a > 0, b > 0 else { return nil }
        return 1 - (gets * b) / (sold * a)
    }

    /// Tacit's wallet does one thing at a time.
    private static var otherBusy: Bool {
        let s = TacitStarfish.shared
        return s.isBusy || s.depositBusy || s.takeOutBusy || s.combineBusy || s.moveBusy || s.giftBusy || s.forceBusy || StarfishReceive.shared.isBusy || TacitTide.shared.needsEngine
    }

    /// Hold: your co-signer opens Starfish, once a sitting, then it is proved
    /// here and handed over. From the signature on nobody is asked for
    /// anything, so it goes on behind the page.
    func swap(coSigner: String) async {
        guard !DemoMode.isActive, step == .ready, let q = quote, q.refused == nil, let from, let to,
              let a = TacitStarfish.assets[from], let b = TacitStarfish.assets[to], let units = Self.units(amount) else { return }
        guard !Self.otherBusy else { step = .failed(Self.waitWords); return }
        let starfish = TacitStarfish.shared, steps = PrivateSendSteps.shared, me = coSigner.lowercased()
        turn += 1
        step = .signing
        var away = false, row: String?
        do {
            let root = try await starfish.key(coSigner) {}
            try await starfish.clearToSend()
            step = .proving
            if steps.run?.isRunning != true {
                steps.forget(.move)
                steps.begin(.move, plan: TacitStarfish.takeOutPlan, swap: true, quiet: true)
                away = steps.sendAway(from: .starfishSwap, landed: String(localized: "Swapping in Starfish"))
                if away { onAway?() }
            }
            let t = try await TacitEngine.shared.starfishSwapStart(root: root, from: a, to: b, units: units, least: q.least, maxFee: q.maxFee,
                                                                   maxBounty: q.maxBounty, next: Self.next(me))
            guard t.from == a, t.to == b, Self.isBox(t.n) else { throw TacitEngineWire.Failure(name: "BadReply", message: "not the swap asked for") }
            // Kept before anyone hears of it: its record is the way back.
            Self.used(t.n, me)
            guard var move = Self.move(t, amount: Double(units) / 1e8 + q.feeOut / 1.25, coSigner: me) else { throw TacitEngineWire.Failure(name: "BadReply", message: "the swap could not be kept") }
            move.swap?.sold = Double(units) / 1e8
            row = move.id
            starfish.add(move)
            step = .sending
            if away { steps.mark(.sent, from: .starfishSwap) }
            let posted = try await TacitEngine.shared.starfishSwapGo()
            row = nil
            // The leader may have taken it without a word: its row follows it.
            if !posted.id.isEmpty { starfish.update(move.id) { $0.swap?.exit = posted.id } }
            if posted.silent { starfish.update(move.id) { $0.silent = true } }
            // While the keys are open: what the relay needs to bring it in.
            if q.brought, let ahead = try? await TacitEngine.shared.starfishSwapAhead(root: root, record: t.record, maxTip: q.maxTip, maxTipBack: q.maxTipBack) {
                starfish.update(move.id) { $0.swap?.ahead = ahead.to > 0; $0.swap?.aheadBack = ahead.back > 0 }
            }
            step = .done
            if away { steps.finish(from: .starfishSwap); step = .ready; quote = nil }
        } catch {
            // The engine going away says nothing about the money: only Tacit's
            // own wallet refusing means nothing left, so the row stands and is
            // asked after.
            let unheard = row != nil && step == .sending && !Self.refused(error)
            if let row, !unheard { starfish.drop(row) }
            await TacitEngine.shared.starfishDepositCancel(swap: true)
            if unheard {
                step = .done
                if away { steps.finish(from: .starfishSwap); step = .ready; quote = nil }
                starfish.stopEngineIfIdle()
                return
            }
            if error is CancellationError, !away { step = .ready } else {
                let words = Self.words(error)
                step = .failed(words)
                if away { steps.fail(words, from: .starfishSwap, nothingMoved: true); step = .ready; quote = nil }
            }
        }
        starfish.stopEngineIfIdle()
    }

    /// Said by Tacit's wallet, not by its page stopping or a reply gone astray.
    static func refused(_ error: Error) -> Bool {
        guard let f = error as? TacitEngineWire.Failure else { return false }
        return !["Stopped", "NotReady", "BadReply", "Crashed"].contains(f.name)
    }

    static func words(_ error: Error) -> String {
        if let f = error as? TacitEngineWire.Failure {
            switch f.name {
            case "RelayMore": return String(localized: "The relay's fee went up. Review it again")
            case "RelayNo": return String(localized: "Tacit's relay didn't take it. Nothing moved")
            case "NoRelay": return String(localized: "Tacit's relay isn't taking moves right now")
            case "PriceMoved": return String(localized: "The price moved. Review it again")
            case "TwoNotes":
                if let most = TacitEngineWire.tac(f.message).map({ NSDecimalNumber(decimal: $0).doubleValue }), most > 0 {
                    return String(localized: "Up to \(TacitStarfish.amountText(most, shared.from ?? "ETH")) goes at once. Take the rest after it lands")
                }
            default: break
            }
        }
        return TacitStarfish.takeOutWords(error)
    }

    // MARK: - Its own addresses

    /// One is used once, so the next swap's is always past the last.
    private static func nextKey(_ coSigner: String) -> String { "tacit.starfish.swap.next.v1." + coSigner.lowercased() }
    private static func next(_ coSigner: String) -> Int? { UserDefaults.standard.object(forKey: nextKey(coSigner)) as? Int }
    private static func used(_ n: Int, _ coSigner: String) {
        if n + 1 > next(coSigner) ?? 0 { UserDefaults.standard.set(n + 1, forKey: nextKey(coSigner)) }
    }

    private static func move(_ t: TacitEngineWire.StarfishSwapTerms, amount: Double, coSigner: String, at: Date = .now) -> TacitStarfish.Move? {
        guard let symbol = TacitStarfish.symbol(t.from), let buys = TacitStarfish.symbol(t.to) else { return nil }
        return .init(id: "swap:" + t.escrow, kind: .swap, symbol: symbol, amount: amount, at: at, coSigner: coSigner,
                     swap: Leg(buys: buys, n: t.n, toBox: t.toBox, fromBox: t.fromBox, deadline: Date(timeIntervalSince1970: t.deadline), record: t.record))
    }

    // MARK: - Following it

    static func line(_ m: TacitStarfish.Move, slow: Bool) -> String {
        guard let s = m.swap else { return "" }
        if canSendBack(m) { return String(localized: "Not swapped · Get it back") }
        if s.askedAt != nil || s.lateAt != nil { return String(localized: "Not swapped · Coming back") }
        if !s.left, slow { return String(localized: "Waiting on Starfish's next block") }
        return String(localized: "Swapping to \(s.buys)")
    }

    /// The relay sends one back by itself once its time is up; half an hour
    /// past that, your account can.
    static func canSendBack(_ m: TacitStarfish.Move) -> Bool {
        guard let s = m.swap, s.lateAt != nil, Date.now > s.deadline.addingTimeInterval(30 * 60) else { return false }
        return s.askedAt.map { Date.now.timeIntervalSince($0) > 15 * 60 } ?? true
    }

    private func state(_ s: Leg) async -> TacitEngineWire.StarfishSwapState? {
        looking += 1
        defer { looking -= 1 }
        return try? await TacitEngine.shared.starfishSwapState(record: s.record)
    }

    /// Whether what it sells is out of Starfish.
    func hasLeft(_ m: TacitStarfish.Move) async -> Bool {
        guard let s = m.swap else { return false }
        if s.left { return true }
        if let id = s.exit, let r = try? await TacitEngine.shared.starfishStatus(id: id), r.ok, r.status == "landed" { return true }
        return await state(s).map { $0.stage != "waiting" } ?? false
    }

    /// Where it stands, asked with no key; true once its row is done.
    func look(_ m: TacitStarfish.Move) async -> Bool {
        let starfish = TacitStarfish.shared
        // A read under way counts what left by itself.
        // One still being handed over is not asked after: the relay would get
        // it from here first.
        guard let s = m.swap, let me = m.coSigner, !starfish.isBusy, !busy else { return false }
        if !s.left, let id = s.exit, let r = try? await TacitEngine.shared.starfishStatus(id: id) {
            if r.status == "refused" {
                starfish.drop(m.id)
                await tell(.moveFailed, m, String(localized: "Starfish didn't take your swap. Nothing moved"))
                return true
            }
            if r.ok, r.status == "landed", !starfish.isBusy { starfish.swapLeft(m.id) }
        }
        guard let now = await state(s), !starfish.isBusy, starfish.moves.contains(where: { $0.id == m.id }) else { return false }
        if now.stage != "waiting" { starfish.swapLeft(m.id) }
        switch now.stage {
        case "arrived":
            guard let got = Self.token(now.got) else { return false }
            // The relay holds a deposit for it: left to the relay a while.
            if s.ahead == true, Date.now.timeIntervalSince(s.arrivedAt ?? .now) < Self.relayBrings {
                if s.arrivedAt == nil { starfish.update(m.id) { $0.swap?.arrivedAt = .now; $0.swap?.got = got } }
                return false
            }
            StarfishReceive.shared.swapped(s.buys, s.n, s.toBox, me, held: got)
            starfish.drop(m.id)
            starfish.landRow(id: m.id, title: String(localized: "Swapped \(TacitStarfish.amountText(s.sold ?? m.amount, m.symbol)) for \(TacitStarfish.amountText(got, s.buys)) in Starfish"))
            await tell(.needsYou, m, String(localized: "Swapped to \(TacitStarfish.amountText(got, s.buys)). Open Casberi to finish adding it"))
            return true
        case "returned":
            guard let back = Self.token(now.back) else { return false }
            if s.aheadBack == true, Date.now.timeIntervalSince(s.arrivedAt ?? .now) < Self.relayBrings {
                if s.arrivedAt == nil { starfish.update(m.id) { $0.swap?.arrivedAt = .now } }
                return false
            }
            StarfishReceive.shared.swapped(m.symbol, s.n, s.fromBox, me, held: back)
            starfish.drop(m.id)
            await tell(.needsYou, m, String(localized: "The price moved, so \(TacitStarfish.amountText(back, m.symbol)) came back. Open Casberi to finish adding it"))
            return true
        case "done":
            // Brought in by Tacit's relay, from the deposits it was handed:
            // Starfish holds it from its next block.
            if s.ahead == true || s.aheadBack == true, let came = now.came {
                let sold = TacitStarfish.amountText(s.sold ?? m.amount, m.symbol)
                starfish.drop(m.id)
                if came == "to" {
                    let got = s.got.map { TacitStarfish.amountText($0, s.buys) } ?? s.buys
                    starfish.landRow(id: m.id, title: String(localized: "Swapped \(sold) for \(got) in Starfish"))
                    await tell(.moveSwapped, m, String(localized: "Swapped \(sold) for \(got) in Starfish"))
                } else {
                    await tell(.moveReturned, m, String(localized: "The price moved, so your \(sold) is back in Starfish"))
                }
                return true
            }
            // Finished on another phone.
            starfish.drop(m.id)
            return true
        case "late":
            if s.lateAt == nil { starfish.update(m.id) { $0.swap?.lateAt = .now } }
            if let row = starfish.moves.first(where: { $0.id == m.id }), row.toldStuck != true, Self.canSendBack(row) {
                starfish.update(m.id) { $0.toldStuck = true }
                await tell(.needsYou, m, String(localized: "Your \(TacitStarfish.amountText(s.sold ?? m.amount, m.symbol)) wasn't swapped. Open Casberi to get it back"))
            }
            return false
        default:
            // Never answered by the leader, or never sent, and an hour past its time with
            // nothing on Ethereum: it never left.
            if s.exit == nil, Date.now > s.deadline.addingTimeInterval(3600) {
                starfish.drop(m.id)
                await tell(.moveFailed, m, String(localized: "Starfish didn't take your swap. Nothing moved"))
                return true
            }
            return false
        }
    }

    private func tell(_ kind: NotifyKind, _ m: TacitStarfish.Move, _ body: String) async {
        await Notifications.outcome(kind, id: "starfish:" + m.id, place: "Starfish", body: body, mark: TacitAccount.name)
    }

    /// Swaps, and what they brought, found by the keys alone: for a phone
    /// that kept nothing. Nothing is said when Ethereum can't be read.
    func find(root: [UInt8], coSigner: String) async {
        let starfish = TacitStarfish.shared, me = coSigner.lowercased()
        guard !busy, !starfish.depositBusy, !starfish.takeOutBusy, !starfish.combineBusy, !starfish.moveBusy, !TacitTide.shared.needsEngine else { return }
        looking += 1
        let found = try? await TacitEngine.shared.starfishSwapRecover(root: root)
        looking -= 1
        guard let found else { return }
        for t in found.swaps {
            Self.used(t.n, me)
            // Arrived or come back already: its money's own row says so.
            guard !starfish.moves.contains(where: { $0.id == "swap:" + t.escrow || ($0.kind == .paidIn && $0.n == t.n) }), let units = TacitEngineWire.eth(t.amount),
                  var move = Self.move(t, amount: NSDecimalNumber(decimal: units).doubleValue, coSigner: me,
                                       at: min(.now, Date(timeIntervalSince1970: t.deadline - 7200))) else { continue }
            // The balance just read is less it already.
            if await hasLeft(move) { move.swap?.left = true }
            starfish.add(move)
        }
        for b in found.boxes {
            Self.used(b.n, me)
            guard let symbol = TacitStarfish.symbol(b.asset), let held = Self.token(b.held), held > 0,
                  !starfish.moves.contains(where: { $0.swap?.n == b.n || $0.id == StarfishReceive.rowID(symbol, b.n, me) }) else { continue }
            StarfishReceive.shared.swapped(symbol, b.n, b.address, me, held: held)
        }
    }

    #if DEBUG
    /// The demo's page: figures made up from its own prices, nothing asked.
    private func sampleQuote(_ from: String, _ to: String, _ sold: Double) {
        let gets = sold * (TacitStarfish.price(from) ?? 1) / (TacitStarfish.price(to) ?? 1) * 0.998
        let each = 0.4 / (TacitStarfish.price(to) ?? 1), run = 0.4 / (TacitStarfish.price(from) ?? 1)
        quote = Quote(gets: gets - each * 2, atLeast: gets * 0.96 - each * 2, runs: run, brings: each, feeOut: run, feeIn: each, under: 0.002, refused: nil, brought: true,
                      least: "0", maxFee: 0, maxBounty: "0")
        step = .ready
    }
    #endif
}
