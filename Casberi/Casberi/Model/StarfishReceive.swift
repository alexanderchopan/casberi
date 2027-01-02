import Foundation
import Observation

/// AN ADDRESS ANY WALLET CAN PAY, INTO STARFISH (2026-12-23; owner: "do 1,
/// 2, 3", of three things Starfish can do that Casberi did not).
///
/// A plain Ethereum address for one token, made from your Starfish keys
/// (Tacit's own deposit box). An exchange or anyone's wallet pays it like any
/// other; Casberi sees the money there with no key, says so, and you finish:
/// proved here, sent by Tacit's relay, which is paid out of what arrived.
/// Your account sends nothing. The payment in is public, as any payment to an
/// Ethereum address; what you do in Starfish after it is not.
///
/// **TACIT'S REWARDS ARE A CHOICE, OFF UNTIL YOU MAKE IT.** Tacit pays
/// Starfish depositors in TAC, but credits nothing to a contract account,
/// which yours is. An address can be tied to your co-signer instead, by its
/// signature, before any money reaches it. That tie is public and permanent,
/// so it trades Private for Yours: such addresses have a range of their own
/// in the engine, and an address given without rewards is never a tied one.
///
/// **THE TIDE POOL'S TOO.** Named by a pool ("TAC/ETH"), the address takes ETH,
/// the pair's token or both, and finishing makes them a share of that pool.
/// Every figure is then the ETH it is worth.
@MainActor
@Observable
final class StarfishReceive {

    static let shared = StarfishReceive()
    private init() {}

    enum Phase: Equatable {
        case idle
        case signing
        case reading
        /// Your co-signer signs that this address's deposits count for it.
        case linking
        case ready(address: String, rewards: Bool)
        /// What reaches Starfish at the least, and the most the relay and
        /// Starfish take, all in the token.
        case finish(arrives: Double, tip: Double, fee: Double)
        case finishing
        case done(Double)
        case failed(String)
    }

    private(set) var phase: Phase = .idle
    /// Which token `phase` is about: another's page never shows it.
    private(set) var symbol = "ETH"
    /// Its page was put away: what it was doing ends, and is not shown.
    @ObservationIgnored private var left = false
    /// What was reviewed, still shown while it is signed and proved.
    struct Quote: Equatable { let arrives: Double, tip: Double, fee: Double }
    private(set) var quoted: Quote?
    /// Too little came: said over the address again, so more can go to it.
    private(set) var short: String?

    /// One address holding money, with the ceilings the page showed.
    private struct Due { let n: Int; let maxTip: String; let maxFee: String; let arrives: Double; var address = "" }
    @ObservationIgnored private var due: [Due] = []

    var isBusy: Bool {
        switch phase {
        case .signing, .reading, .linking, .finishing: true
        default: false
        }
    }

    static let service = "Tacit rewards"
    private static let bindURL = URL(string: "https://tacit-points.onrender.com/starfish/box-bind")!

    /// Handed to the relay in the last half hour: what the address still
    /// holds is on its way, never offered twice. Past that it is offered
    /// again, since a send that landed would have emptied it.
    static func onItsWay(_ m: TacitStarfish.Move) -> Bool {
        m.finishedAt.map { Date.now.timeIntervalSince($0) < 30 * 60 } ?? false
    }

    nonisolated static func rowID(_ symbol: String, _ n: Int, _ coSigner: String) -> String { "paid:\(symbol):\(n):\(coSigner.lowercased())" }

    /// The least worth sending to `symbol`'s address: under it the relay and
    /// Starfish would take all of it (the engine calls less than the first
    /// figure nothing at all).
    static func least(_ symbol: String) -> Double {
        let floors: [String: Double] = ["ETH": 0.002, "TAC": 2, "DAI": 3, "wstETH": 0.002]
        return max(floors[symbol] ?? 0, (TacitStarfish.shared.terms?.fee[symbol] ?? 0) * 1.7) * 1.1
    }

    /// What an amount paid in for `symbol` is said in.
    nonisolated static func unit(_ symbol: String) -> String { TacitTide.pool(named: symbol) == nil ? symbol : "ETH" }

    /// Money waiting to be finished in `symbol`.
    func waiting(_ symbol: String) -> Bool {
        TacitStarfish.shared.moves.contains { $0.kind == .paidIn && $0.symbol == symbol && TacitStarfish.shared.shown($0) }
    }

    // MARK: - The address

    /// The address for `symbol`, or what an earlier one holds, to finish.
    func open(symbol: String, rewards: Bool, coSigner: String) async {
        let starfish = TacitStarfish.shared, me = coSigner.lowercased()
        guard !DemoMode.isActive, !isBusy else { return }
        if let pool = TacitTide.pool(named: symbol) { await open(pool, coSigner: coSigner); return }
        guard let asset = TacitStarfish.assets[symbol] else { return }
        // Tacit's wallet does one thing at a time.
        guard !starfish.depositBusy, !starfish.takeOutBusy, !starfish.combineBusy, !starfish.moveBusy, !StarfishSwap.shared.busy else {
            self.symbol = symbol
            phase = .failed(String(localized: "Starfish is finishing another move. Try again in a minute"))
            return
        }
        // Known to hold money, the page offered no choice about rewards.
        let known = waiting(symbol)
        self.symbol = symbol
        left = false
        due = []
        short = nil
        quoted = nil
        do {
            phase = .signing
            let root = try await starfish.key(coSigner) {}
            phase = .reading
            await starfish.readTerms()
            let state = try await TacitEngine.shared.starfishReceiveState(root: root, asset: asset, rewards: rewards,
                                                                                also: starfish.moves.filter { $0.kind == .paidIn && $0.symbol == symbol && $0.coSigner == me && StarfishSwap.isBox($0.n) }.compactMap(\.n))
            let paid = state.waiting.compactMap { b in Self.token(b.held).map { (box: b, held: $0) } }
                .filter { p in !starfish.moves.contains { $0.id == Self.rowID(symbol, p.box.n, me) && Self.onItsWay($0) } }
            // Finished on another phone, or on its way: no longer waiting.
            for m in starfish.moves where m.kind == .paidIn && m.symbol == symbol && m.coSigner == me && m.ready != nil && !paid.contains(where: { Self.rowID(symbol, $0.box.n, me) == m.id }) {
                starfish.update(m.id) { $0.ready = nil }
            }
            // Found by the keys alone, so a new phone shows them too.
            for p in paid { keep(symbol, p.box.n, p.box.address, me, rewards: p.box.rewards == true, ready: p.held) }
            let boxes = paid.map { Paid(n: $0.box.n, address: $0.box.address, held: $0.held, rewards: $0.box.rewards == true) }
            // One too small to finish is shown for more only as what it is:
            // never a tied address where you chose none, nor the reverse.
            if boxes.isEmpty || !quote(symbol, boxes, tip: state.tip, room: state.room, choice: known ? nil : rewards) {
                if rewards { try await link(state.next.address, coSigner: coSigner) }
                keep(symbol, state.next.n, state.next.address, me, rewards: rewards)
                phase = .ready(address: state.next.address, rewards: rewards)
            }
        } catch is CancellationError {
            phase = .idle
        } catch {
            phase = .failed(Self.words(error))
        }
        settle()
        starfish.stopEngineIfIdle()
    }

    /// The same for a pool: its address, or what one holds, to finish. One at
    /// a time; another that was paid keeps its row.
    private func open(_ pool: TacitTide.Pool, coSigner: String) async {
        let starfish = TacitStarfish.shared, me = coSigner.lowercased()
        symbol = pool.name
        left = false
        due = []
        short = nil
        quoted = nil
        guard !TacitTide.shared.needsEngine, !StarfishSwap.shared.busy, !starfish.depositBusy, !starfish.takeOutBusy, !starfish.combineBusy, !starfish.moveBusy else {
            phase = .failed(TacitTide.waitWords)
            return
        }
        do {
            phase = .signing
            let root = try await starfish.key(coSigner) {}
            phase = .reading
            let state = try await TacitEngine.shared.tideInboxState(root: root, slot: pool.slot)
            let paid = state.waiting.filter { b in !starfish.moves.contains { $0.id == Self.rowID(pool.name, b.n, me) && Self.onItsWay($0) } }
            for m in starfish.moves where m.kind == .paidIn && m.symbol == pool.name && m.coSigner == me && m.ready != nil && !paid.contains(where: { Self.rowID(pool.name, $0.n, me) == m.id }) {
                starfish.update(m.id) { $0.ready = nil }
            }
            for b in paid { keep(pool.name, b.n, b.address, me, rewards: false, ready: Self.token(b.held)) }
            if let b = paid.first(where: { $0.small != true }) {
                guard let most = state.tipMost else { throw TacitEngineWire.Failure(name: "NoRelay", message: "the relay gave no price") }
                let q = try await TacitEngine.shared.tideInboxStart(root: root, slot: pool.slot, n: b.n, maxTip: most)
                // Its figures are all this asked for: the hold asks afresh.
                await TacitEngine.shared.tideInboxCancel()
                guard let worth = Self.token(q.worth), worth > 0, let tip = Self.token(q.tip), let fee = Self.token(q.fee) else {
                    throw TacitEngineWire.Failure(name: "BadReply", message: "the figures could not be read")
                }
                let shown = Quote(arrives: worth * 0.98, tip: tip * 1.5, fee: fee * 1.25)
                due = [Due(n: b.n, maxTip: most, maxFee: "", arrives: shown.arrives, address: b.address)]
                quoted = shown
                phase = .finish(arrives: shown.arrives, tip: shown.tip, fee: shown.fee)
            } else {
                let at = paid.first ?? state.next
                if !paid.isEmpty { short = String(localized: "Too little for fees. Send more to this address") }
                if let tip = Self.token(state.tip) { poolLeast = tip * 15 }
                keep(pool.name, at.n, at.address, me, rewards: false, ready: paid.isEmpty ? nil : Self.token(at.held))
                phase = .ready(address: at.address, rewards: false)
            }
        } catch is CancellationError {
            phase = .idle
        } catch {
            phase = .failed(Self.words(error))
        }
        settle()
        starfish.stopEngineIfIdle()
    }

    /// The least worth sending a pool's address, by the relay's price now:
    /// Tacit takes nothing whose tip is over a tenth of it.
    private(set) var poolLeast: Double?

    private func finish(_ pool: TacitTide.Pool, _ d: Due, _ shown: Quote, coSigner: String) async {
        let starfish = TacitStarfish.shared, tide = TacitTide.shared, id = Self.rowID(pool.name, d.n, coSigner)
        do {
            let root = try await starfish.key(coSigner) { phase = .signing }
            phase = .finishing
            let q = try await TacitEngine.shared.tideInboxStart(root: root, slot: pool.slot, n: d.n, maxTip: d.maxTip)
            // Held to what the page showed: a price that moved asks again.
            guard let worth = Self.token(q.worth), let fee = Self.token(q.fee), worth >= shown.arrives, fee <= shown.fee else {
                await TacitEngine.shared.tideInboxCancel()
                throw TacitEngineWire.Failure(name: "PriceMoved", message: "less than the page showed")
            }
            let made = try await TacitEngine.shared.tideInboxGo()
            // Its record is kept before it leaves, as a Starfish finish's is.
            starfish.update(id) { $0.finishedAt = .now }
            tide.keepPaid(id: made.id, slot: pool.slot, eth: worth, reclaim: made.reclaim, from: d.address)
            if (try? await TacitEngine.shared.tideInboxSend()) == false {
                tide.dropPaid(made.id)
                starfish.update(id) { $0.finishedAt = nil }
                throw TacitEngineWire.Failure(name: "RelayNo", message: "the relay did not take it")
            }
            starfish.update(id) { $0.ready = nil }
            phase = .done(shown.arrives)
        } catch is CancellationError {
            await TacitEngine.shared.tideInboxCancel()
            phase = .finish(arrives: shown.arrives, tip: shown.tip, fee: shown.fee)
            settle()
            return
        } catch {
            await TacitEngine.shared.tideInboxCancel()
            phase = .failed(Self.words(error))
        }
        due = []
        settle()
        starfish.stopEngineIfIdle()
    }

    /// The page went while this worked: nothing of it stays to be shown.
    private func settle() {
        guard left else { return }
        phase = .idle
        short = nil
        due = []
    }

    /// What a swap brought, or sent back, to an address of its own.
    func swapped(_ symbol: String, _ n: Int, _ address: String, _ coSigner: String, held: Double) {
        keep(symbol, n, address, coSigner, rewards: false, ready: held)
    }

    /// One nothing has reached, given out again: watched as if made now, or a
    /// payment to it would be looked for seldom, and after half a year never.
    func givenAgain(_ m: TacitStarfish.Move) {
        keep(m.symbol, m.n ?? 0, m.box ?? "", m.coSigner ?? "", rewards: m.rewards)
    }

    /// Kept before it is shown, so one that is given out is always watched.
    private func keep(_ symbol: String, _ n: Int, _ address: String, _ coSigner: String, rewards: Bool? = nil, ready: Double? = nil) {
        let starfish = TacitStarfish.shared, id = Self.rowID(symbol, n, coSigner)
        let old = starfish.moves.first { $0.id == id }
        starfish.add(.init(id: id, kind: .paidIn, symbol: symbol, amount: ready ?? 0, at: .now, box: address.lowercased(), n: n, ready: ready,
                           finishedAt: old?.finishedAt, rewards: rewards ?? old?.rewards, coSigner: coSigner))
    }

    // MARK: - Rewards

    /// What Tacit's rewards service asks an address to sign, byte for byte.
    nonisolated static func rewardsMessage(box: String, address: String) -> String {
        "Tacit Starfish points\nDeposits from box \(box.lowercased()) count for \(address.lowercased())"
    }

    /// Ties `box` to your co-signer. Refused once the address holds or held
    /// anything, so it comes before the address is shown. Asking again for
    /// the same pair is answered yes.
    private func link(_ box: String, coSigner: String) async throws {
        // Signed once: shown again, it needs no second ask.
        if TacitStarfish.shared.moves.contains(where: { $0.kind == .paidIn && $0.box == box.lowercased() && $0.rewards == true && $0.coSigner == coSigner.lowercased() }) { return }
        phase = .linking
        let signature = try await TacitPocket.signRewards(Self.rewardsMessage(box: box, address: coSigner), coSigner: coSigner)
        phase = .reading
        var request = URLRequest(url: Self.bindURL)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "box": box.lowercased(), "address": coSigner.lowercased(),
            "signature": "0x" + signature.map { String(format: "%02x", $0) }.joined(),
        ])
        guard let (data, http) = await IngestSupport.sendRequest(request, service: Self.service), http.statusCode == 200,
              (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] == nil else {
            throw TacitEngineWire.Failure(name: "Rewards", message: "the rewards service did not take it")
        }
    }

    // MARK: - Finishing

    private struct Paid { let n: Int; let address: String; let held: Double; let rewards: Bool }

    /// False when nothing there can be finished, and none is of the kind
    /// `choice` asks for: a new address is given instead.
    private func quote(_ symbol: String, _ paid: [Paid], tip tipHex: String?, room roomHex: String, choice: Bool?) -> Bool {
        guard let tipHex, let tip = Self.token(tipHex), let tipWei = TacitEngineWire.eth(tipHex).map({ $0 * pow(Decimal(10), 18) }) else {
            phase = .failed(String(localized: "Tacit's relay isn't taking moves right now"))
            return true
        }
        guard let fee = TacitStarfish.shared.terms?.fee[symbol] else {
            phase = .failed(String(localized: "Starfish could not be read"))
            return true
        }
        // Gas can move by the hold: the page shows the most each may take,
        // and past it the engine stops with the money where it is.
        let tipMost = tip * 1.5, feeMost = fee * 1.25
        let maxTip = NSDecimalNumber(decimal: tipWei * Decimal(string: "1.5")!).rounding(accordingToBehavior: Self.whole).stringValue
        let maxFee = String(UInt64((feeMost * 1e8).rounded(.up)))
        // One too small to pay its own way waits for more.
        let worth = paid.filter { $0.held > tipMost + feeMost }
        guard !worth.isEmpty else {
            guard let again = paid.first(where: { choice == nil || $0.rewards == choice }) else { return false }
            short = String(localized: "Too little \(symbol) for fees. Send more to this address")
            phase = .ready(address: again.address, rewards: again.rewards)
            return true
        }
        let into = worth.reduce(0) { $0 + $1.held }
        if let room = TacitEngineWire.tac(roomHex).map({ NSDecimalNumber(decimal: $0).doubleValue }), into > room {
            phase = .failed(String(localized: "Starfish has room for \(TacitStarfish.amountText(room, symbol)). Your money waits at its address"))
            return true
        }
        due = worth.map { Due(n: $0.n, maxTip: maxTip, maxFee: maxFee, arrives: $0.held - tipMost - feeMost) }
        let count = Double(due.count)
        let q = Quote(arrives: due.reduce(0) { $0 + $1.arrives }, tip: tipMost * count, fee: feeMost * count)
        quoted = q
        phase = .finish(arrives: q.arrives, tip: q.tip, fee: q.fee)
        return true
    }

    private static let whole = NSDecimalNumberHandler(roundingMode: .up, scale: 0, raiseOnExactness: false, raiseOnOverflow: false,
                                                      raiseOnUnderflow: false, raiseOnDivideByZero: false)

    /// Hold: each address proved here and handed to Tacit's relay, which
    /// sends it and is paid from it.
    func finish(symbol: String, coSigner: String) async {
        guard symbol == self.symbol, case .finish(let arrives, let tip, let fee) = phase, let one = due.first else { return }
        if let pool = TacitTide.pool(named: symbol) {
            await finish(pool, one, Quote(arrives: arrives, tip: tip, fee: fee), coSigner: coSigner)
            return
        }
        guard let asset = TacitStarfish.assets[symbol] else { return }
        let starfish = TacitStarfish.shared
        var moved = 0.0
        do {
            // The key goes with a trip to the background: asked again.
            let root = try await starfish.key(coSigner) { phase = .signing }
            phase = .finishing
            for d in due {
                let id = Self.rowID(symbol, d.n, coSigner)
                let made = try await TacitEngine.shared.starfishReceiveFinish(root: root, asset: asset, n: d.n, maxTip: d.maxTip, maxFee: d.maxFee)
                // Marked, and its record kept, before it leaves: an app closed
                // part way never offers the same money twice, and can still
                // get back a deposit no block takes.
                starfish.update(id) { $0.finishedAt = .now }
                starfish.add(.init(id: made.id, kind: .add, symbol: symbol, amount: d.arrives, at: .now, reclaim: made.reclaim, from: id))
                // Only a plain no puts it back. No answer at all may still
                // land: `look` reads the address again after a while.
                if (try? await TacitEngine.shared.starfishReceiveSend()) == false {
                    starfish.drop(made.id)
                    starfish.update(id) { $0.finishedAt = nil }
                    throw TacitEngineWire.Failure(name: "RelayNo", message: "the relay did not take it")
                }
                starfish.update(id) { $0.ready = nil }
                moved += d.arrives
            }
            phase = .done(moved)
        } catch is CancellationError {
            phase = moved > 0 ? .done(moved) : .finish(arrives: arrives, tip: tip, fee: fee)
            if moved == 0 { settle(); return }
        } catch {
            // What was handed over stays so; the rest waits at its address.
            phase = moved > 0 ? .done(moved) : .failed(Self.words(error))
        }
        due = []
        settle()
        starfish.stopEngineIfIdle()
    }

    /// One address asked after with no key (`TacitStarfish.watch`): true
    /// once it holds a payment, and you are told the first time.
    func look(_ m: TacitStarfish.Move) async -> Bool {
        guard !Self.onItsWay(m), let address = m.box else { return false }
        let pool = TacitTide.pool(named: m.symbol), read: TacitEngineWire.StarfishBox?
        if let pool {
            read = try? await TacitEngine.shared.tideInboxBox(slot: pool.slot, address: address)
        } else if let asset = TacitStarfish.assets[m.symbol] {
            read = try? await TacitEngine.shared.starfishReceiveBox(asset: asset, address: address)
        } else { return false }
        guard let b = read, let held = Self.token(b.held) else { return false }
        let starfish = TacitStarfish.shared
        // It may have been finished, or handed over, while this was read.
        guard let now = starfish.moves.first(where: { $0.id == m.id }), !Self.onItsWay(now), phase != .finishing else { return false }
        guard b.ready else {
            // Finished on another phone, or taken while the app was closed.
            if now.ready != nil { starfish.update(m.id) { $0.ready = nil } }
            // A swap's address is used once: finished elsewhere, it is over.
            if StarfishSwap.isBox(now.n), now.finishedAt == nil, b.created == true { starfish.drop(m.id); return true }
            return false
        }
        // Nothing was ever completed there, so a finish handed over long ago
        // never landed: its row goes, and the money is offered again.
        if now.finishedAt != nil, b.created == false {
            for old in starfish.moves where old.kind == .add && old.from == m.id { starfish.drop(old.id) }
            if pool != nil { TacitTide.shared.dropPaid(from: address) }
        }
        let told = now.ready != nil
        starfish.update(m.id) { $0.ready = held; $0.finishedAt = nil }
        if told { return true }
        await Notifications.outcome(.needsYou, id: "starfish:\(m.id):\(Int(Date().timeIntervalSince1970))", place: pool == nil ? "Starfish" : "Tide Pool",
                                    body: pool == nil ? String(localized: "\(TacitStarfish.amountText(held, m.symbol)) arrived. Finish adding it to Starfish")
                                        : String(localized: "About \(TacitStarfish.amountText(held, "ETH")) arrived. Finish adding it to the Tide Pool"),
                                    mark: TacitAccount.name)
        return true
    }

    /// The page put away, or another token picked.
    func close() {
        if isBusy { left = true; return }
        phase = .idle
        short = nil
        due = []
        TacitStarfish.shared.stopEngineIfIdle()
    }

    func forget() {
        phase = .idle
        short = nil
        due = []
    }

    // MARK: - Words

    /// A token's base units (1e-18, 0x-hex) as an amount.
    private static func token(_ hex: String?) -> Double? {
        hex.flatMap(TacitEngineWire.eth).map { NSDecimalNumber(decimal: $0).doubleValue }
    }

    static func words(_ error: Error) -> String {
        if let f = error as? TacitEngineWire.Failure {
            switch f.name {
            case "RelayMore": return String(localized: "The relay's fee went up. Review it again")
            case "RelayNo": return String(localized: "Tacit's relay refused. Your money is still at its address")
            case "PriceMoved": return String(localized: "The price moved. Review it again")
            case "NoRelay": return String(localized: "Tacit's relay isn't taking moves right now")
            case "TooSmall": return String(localized: "Too little for fees. Send more to this address")
            case "BoxEmpty": return String(localized: "Nothing is waiting there now")
            case "Rewards": return String(localized: "Tacit rewards didn't answer. Retry, or turn them off")
            default: break
            }
            if TacitStarfish.feeRefused(f.message) { return String(localized: "Starfish's fee went up. Review it again") }
        }
        return TacitStarfish.depositWords(error)
    }

    #if DEBUG
    /// `-starfishReceiveSample address|rewards|finish`: the page drawn on the
    /// demo, no address anyone could pay, nothing sent.
    func sample(_ how: String, _ symbol: String) {
        self.symbol = symbol
        let address = "0x0000000000000000000000000000000000005f15"
        quoted = how == "finish" ? Quote(arrives: 0.0494, tip: 0.0002, fee: 0.0004) : nil
        phase = how == "finish" ? .finish(arrives: 0.0494, tip: 0.0002, fee: 0.0004) : .ready(address: address, rewards: how == "rewards")
    }
    #endif
}
